%% Build irrigation_model.slx programmatically (added Dec 2026)
% One week of a plant pot: weather -> soil water balance -> soil probe on
% the Arduino ADC -> Arduino Uno hysteresis logic -> relay + solenoid valve,
% side by side with a pot watered by a fixed daily timer.
% Time unit in the model is HOURS. Run once, then run_irrigation_model.
mdl  = 'irrigation_model';
here = fileparts(mfilename('fullpath'));
addpath(fullfile(here, '..'));
if bdIsLoaded(mdl), close_system(mdl, 0); end
if exist(fullfile(here, [mdl '.slx']), 'file'), delete(fullfile(here, [mdl '.slx'])); end
new_system(mdl);  open_system(mdl);
set_param(mdl, 'PreLoadFcn', 'addpath(fullfile(fileparts(get_param(bdroot,''FileName'')), ''..'')); irrigation_params;', ...
    'InitFcn', 'irrigation_params;', 'StopTime', '168', 'SolverType', 'Fixed-step', 'Solver', 'ode3', ...
    'FixedStep', '1/60', 'ReturnWorkspaceOutputs', 'on');
evalin('base', 'irrigation_params');

%% --- Weather (what the DHT11 sees) and evapotranspiration ---
add_block('simulink/Sources/Clock', [mdl '/Clock (h)'], 'Position', [30 140 60 170]);
wx = {'Air temperature', 'T'; 'Air humidity', 'RH'; 'Evapotranspiration', 'ET'};
for k = 1:3
    add_block('simulink/Lookup Tables/1-D Lookup Table', [mdl '/' wx{k,1}], 'Table', wx{k,2}, ...
        'BreakpointsForDimension1', 't', 'Position', [120 40+110*(k-1) 200 90+110*(k-1)]);
    add_line(mdl, 'Clock (h)/1', [wx{k,1} '/1'], 'autorouting', 'smart');
end
% DHT11: whole-degree / whole-percent resolution, read once a minute
dn = {'DHT11 temp', 'Air temperature'; 'DHT11 humidity', 'Air humidity'};
for k = 1:2
    add_block('simulink/Discontinuities/Quantizer', [mdl '/' dn{k,1} ' step'], 'QuantizationInterval', '1', ...
        'Position', [250 45+110*(k-1) 290 85+110*(k-1)]);
    add_block('simulink/Discrete/Zero-Order Hold', [mdl '/' dn{k,1} ' read'], 'SampleTime', 'dt', ...
        'Position', [380 45+110*(k-1) 420 85+110*(k-1)]);
    add_line(mdl, [dn{k,2} '/1'], [dn{k,1} ' step/1'], 'autorouting', 'smart');
    add_line(mdl, [dn{k,1} ' step/1'], [dn{k,1} ' read/1'], 'autorouting', 'smart');
end

%% --- Pot 1: sensor-controlled ---
soilcode = @(fn) [ ...
'function dsm = ' fn '(sm, valve, ET, P)' newline ...
'% Root-zone water balance, all water in mm (1 L on 1 m^2 = 1 mm), time in h.' newline ...
'in_mmh  = valve * P.valve.flow * 60 / P.pot.area;            % drip from the solenoid valve' newline ...
'stressF = min(1, max(0, (sm - P.soil.wp)/(P.soil.stress - P.soil.wp)));  % stomata close when dry' newline ...
'drain   = max(0, sm - P.soil.fc) * P.soil.kdrain;           % water above field capacity drains' newline ...
'dsm = (in_mmh - ET*stressF)/P.pot.depth - drain;' newline];
add_mfb(mdl, 'Pot water balance', soilcode('pot_sensor'), [480 300 620 380], {'P'});
add_block('simulink/Continuous/Integrator', [mdl '/Soil moisture'], 'InitialCondition', 'soil.sm0', ...
    'Position', [670 325 700 355]);
add_line(mdl, 'Pot water balance/1', 'Soil moisture/1');
add_line(mdl, 'Soil moisture/1', 'Pot water balance/1', 'autorouting', 'smart');
add_line(mdl, 'Evapotranspiration/1', 'Pot water balance/3', 'autorouting', 'smart');

% Soil probe -> Uno analog pin (10-bit ADC)
add_block('simulink/Math Operations/Gain', [mdl '/Probe slope'], 'Gain', '-(adc.dry - adc.wet)/soil.sat', ...
    'Position', [750 320 810 360]);
add_block('simulink/Sources/Constant', [mdl '/Dry reading'], 'Value', 'adc.dry', 'Position', [760 390 800 410]);
add_block('simulink/Sources/Random Number', [mdl '/Probe and ADC noise'], 'Variance', 'adc.noise^2', ...
    'Seed', '21', 'SampleTime', 'dt', 'Position', [750 430 800 460]);
add_block('simulink/Math Operations/Sum', [mdl '/Probe voltage'], 'Inputs', '+++', 'Position', [850 330 870 410]);
add_block('simulink/Discontinuities/Saturation', [mdl '/0-1023 range'], 'UpperLimit', '1023', 'LowerLimit', '0', ...
    'Position', [900 350 940 390]);
add_block('simulink/Discontinuities/Quantizer', [mdl '/10-bit ADC'], 'QuantizationInterval', '1', ...
    'Position', [970 350 1010 390]);
add_block('simulink/Discrete/Zero-Order Hold', [mdl '/analogRead A0'], 'SampleTime', 'dt', ...
    'Position', [1040 350 1080 390]);
add_line(mdl, 'Soil moisture/1', 'Probe slope/1', 'autorouting', 'smart');
add_line(mdl, 'Probe slope/1', 'Probe voltage/1', 'autorouting', 'smart');
add_line(mdl, 'Dry reading/1', 'Probe voltage/2', 'autorouting', 'smart');
add_line(mdl, 'Probe and ADC noise/1', 'Probe voltage/3', 'autorouting', 'smart');
add_line(mdl, 'Probe voltage/1', '0-1023 range/1');
add_line(mdl, '0-1023 range/1', '10-bit ADC/1');
add_line(mdl, '10-bit ADC/1', 'analogRead A0/1');

% Arduino Uno logic, called once a minute
add_mfb(mdl, 'Arduino Uno controller', [ ...
'function [valve, pct] = uno(raw, P)' newline ...
'% Called every minute. Reads the probe every T_idle min (every T_water' newline ...
'% min while watering), converts to moisture % and switches the relay' newline ...
'% with two thresholds (hysteresis) so it does not chatter.' newline ...
'persistent on wait lastPct' newline ...
'if isempty(on), on = false; wait = 0; lastPct = 0; end' newline ...
'if wait <= 0' newline ...
'    lastPct = 100 * P.soil.sat * (P.adc.dry - raw)/(P.adc.dry - P.adc.wet);' newline ...
'    if ~on && lastPct < P.ctrl.on_pct,  on = true;  end' newline ...
'    if  on && lastPct > P.ctrl.off_pct, on = false; end' newline ...
'    if on, wait = P.ctrl.T_water; else, wait = P.ctrl.T_idle; end' newline ...
'end' newline ...
'wait = wait - 1;' newline ...
'valve = double(on);  pct = lastPct;' newline], [1130 330 1290 410], {'P'});
add_line(mdl, 'analogRead A0/1', 'Arduino Uno controller/1');
% relay + valve switch in ~tens of ms: instant at a 1-minute step (gain 1 = 0/1 valve command)
add_block('simulink/Math Operations/Gain', [mdl '/Relay + solenoid valve'], 'Gain', '1', ...
    'Position', [1340 340 1390 370]);
add_line(mdl, 'Arduino Uno controller/1', 'Relay + solenoid valve/1');
add_line(mdl, 'Relay + solenoid valve/1', 'Pot water balance/2', 'autorouting', 'smart');

%% --- Pot 2: same pot on a fixed daily timer (baseline) ---
add_block('simulink/Discrete/Zero-Order Hold', [mdl '/Clock read'], 'SampleTime', 'dt', 'Position', [330 560 370 590]);
add_line(mdl, 'Clock (h)/1', 'Clock read/1', 'autorouting', 'smart');
add_mfb(mdl, 'Daily timer', [ ...
'function valve = daily_timer(th, P)' newline ...
'% Opens the valve at timer.hour every day for exactly timer.litres.' newline ...
'% The last minute is only partly open, so the dose is not rounded up.' newline ...
'persistent left' newline ...
'if isempty(left), left = 0; end' newline ...
'if abs(mod(th, 24) - P.timer.hour) < 1/120, left = P.timer.litres / P.valve.flow; end' newline ...
'valve = min(1, left);  left = left - valve;' newline], [400 550 520 600], {'P'});
add_line(mdl, 'Clock read/1', 'Daily timer/1');
add_mfb(mdl, 'Pot water balance (timer)', soilcode('pot_timer'), [580 540 720 620], {'P'});
add_block('simulink/Continuous/Integrator', [mdl '/Soil moisture (timer)'], 'InitialCondition', 'soil.sm0', ...
    'Position', [770 565 800 595]);
add_line(mdl, 'Daily timer/1', 'Pot water balance (timer)/2', 'autorouting', 'smart');
add_line(mdl, 'Pot water balance (timer)/1', 'Soil moisture (timer)/1');
add_line(mdl, 'Soil moisture (timer)/1', 'Pot water balance (timer)/1', 'autorouting', 'smart');
add_line(mdl, 'Evapotranspiration/1', 'Pot water balance (timer)/3', 'autorouting', 'smart');

%% --- Water used and battery charge ---
wl = {'Water used', 'Relay + solenoid valve/1', [1450 440]; 'Timer water', 'Daily timer/1', [900 660]};
for k = 1:2
    p = wl{k,3};
    add_block('simulink/Math Operations/Gain', [mdl '/' wl{k,1} ' L per h'], 'Gain', 'valve.flow*60', ...
        'Position', [p(1) p(2) p(1)+50 p(2)+30]);
    add_block('simulink/Continuous/Integrator', [mdl '/' wl{k,1} ' (L)'], 'Position', [p(1)+130 p(2) p(1)+160 p(2)+30]);
    add_line(mdl, wl{k,2}, [wl{k,1} ' L per h/1'], 'autorouting', 'smart');
    add_line(mdl, [wl{k,1} ' L per h/1'], [wl{k,1} ' (L)/1']);
end
add_block('simulink/Math Operations/Gain', [mdl '/Valve current'], 'Gain', 'I_valve', 'Position', [1450 520 1500 550]);
add_block('simulink/Sources/Constant', [mdl '/Uno + sensors current'], 'Value', 'I_idle', 'Position', [1440 580 1500 600]);
add_block('simulink/Math Operations/Sum', [mdl '/Battery current'], 'Inputs', '++', 'Position', [1540 530 1560 590]);
add_block('simulink/Continuous/Integrator', [mdl '/Charge used (Ah)'], 'Position', [1600 545 1630 575]);
add_line(mdl, 'Relay + solenoid valve/1', 'Valve current/1', 'autorouting', 'smart');
add_line(mdl, 'Valve current/1', 'Battery current/1', 'autorouting', 'smart');
add_line(mdl, 'Uno + sensors current/1', 'Battery current/2', 'autorouting', 'smart');
add_line(mdl, 'Battery current/1', 'Charge used (Ah)/1');

%% --- Logging ---
sigs = {'sm','Soil moisture/1'; 'sm_t','Soil moisture (timer)/1'; 'valve','Relay + solenoid valve/1'; ...
        'valve_t','Daily timer/1'; 'raw','analogRead A0/1'; 'pct','Arduino Uno controller/2'; ...
        'T_dht','DHT11 temp read/1'; 'RH_dht','DHT11 humidity read/1'; 'water','Water used (L)/1'; ...
        'water_t','Timer water (L)/1'; 'Ah','Charge used (Ah)/1'};
for k = 1:size(sigs,1)
    b = [mdl '/log_' sigs{k,1}];
    add_block('simulink/Sinks/To Workspace', b, 'VariableName', sigs{k,1}, 'SaveFormat', 'Timeseries', ...
        'Position', [1750 20+55*k 1810 40+55*k]);
    add_line(mdl, sigs{k,2}, ['log_' sigs{k,1} '/1'], 'autorouting', 'smart');
end
a = Simulink.Annotation([mdl '/Smart plant irrigation: pot, soil probe, Arduino logic and valve. Time in hours (added Dec 2026, not part of the original project)']);
a.Position = [30 720 800 740];
save_system(mdl, fullfile(here, [mdl '.slx']));
fprintf('Saved %s\n', fullfile(here, [mdl '.slx']));

function add_mfb(mdl, name, code, pos, params)
    blk = [mdl '/' name];
    add_block('simulink/User-Defined Functions/MATLAB Function', blk, 'Position', pos);
    ch = sfroot().find('-isa', 'Stateflow.EMChart', 'Path', blk);
    ch.Script = code;
    for k = 1:numel(params)
        d = ch.find('-isa', 'Stateflow.Data', 'Name', params{k});
        d.Scope = 'Parameter';
    end
end
