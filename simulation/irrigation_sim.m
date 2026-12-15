%% Smart plant irrigation: soil, sensor and controller simulation (added Dec 2026)
% -------------------------------------------------------------------------
% Simulation written in December 2026 as a follow-up to the Arduino
% project. It is NOT part of the original project files.
%
% What it does
%   1. Models the water in a plant pot (soil moisture), drying through
%      evapotranspiration that depends on air temperature and humidity
%      (what the DHT11 measures), with a hot spell in the middle of the week.
%   2. Models the soil-moisture probe as a noisy 10-bit Arduino ADC reading.
%   3. Runs the Arduino logic: read sensors, open the solenoid valve through
%      the relay when the soil is too dry, close it when wet enough
%      (two thresholds, so the relay doesn't chatter).
%   4. Compares it with watering on a fixed daily timer, and estimates how
%      long the Li-ion pack lasts.
%
% Pot, soil, valve and battery values are typical assumptions.
%
% Run:  irrigation_sim      (plots are also saved to ./results)
% -------------------------------------------------------------------------
if ~exist('SHOW_FIGS', 'var'), SHOW_FIGS = true; end
clearvars -except SHOW_FIGS
here   = fileparts(mfilename('fullpath'));
outDir = fullfile(here, 'results');
if ~exist(outDir, 'dir'), mkdir(outDir); end
%% 1-3. Pot, soil, hardware and weather (shared with the Simulink model)
irrigation_params;

%% 4. Simulate both strategies
[sm, valveOn, readings] = run_case('sensor', t, dt, ET, pot, soil, valve, adc, ctrl, timer);
[sm_t, valveOn_t]       = run_case('timer',  t, dt, ET, pot, soil, valve, adc, ctrl, timer);

water_s = sum(valveOn)  *dt*60*valve.flow;   % litres
water_t = sum(valveOn_t)*dt*60*valve.flow;
stress_s = sum(sm   < soil.stress)*dt;  stress_t = sum(sm_t < soil.stress)*dt;
over_s   = sum(sm   > soil.fc)*dt;      over_t   = sum(sm_t > soil.fc)*dt;
Ah_week  = I_idle*7*24 + I_valve*sum(valveOn)*dt;
days_bat = bat.Ah / (Ah_week/7);

fprintf('\n--- Irrigation simulation results (7 days) ---\n');
fprintf('                       Sensor control   Daily timer\n');
fprintf('Water used (L)        : %8.1f        %8.1f\n', water_s, water_t);
fprintf('Hours water-stressed  : %8.1f        %8.1f\n', stress_s, stress_t);
fprintf('Hours waterlogged     : %8.1f        %8.1f\n', over_s, over_t);
fprintf('Valve openings        : %8d\n', sum(diff([0; valveOn > 0]) == 1));
fprintf('Battery: %.2f Ah used per week -> about %.1f days on a %.1f Ah pack\n', Ah_week, days_bat, bat.Ah);
valveAh = I_valve*sum(valveOn)*dt;
Ah_u = I_sleep_uno*7*24 + valveAh;   Ah_b = I_sleep_bare*7*24 + valveAh;
fprintf('Uno sleeping between readings      : about %.1f days\n', bat.Ah/(Ah_u/7));
fprintf('Bare ATmega/Pro Mini, sleeping     : about %.0f days\n', bat.Ah/(Ah_b/7));

%% 5. Plots
vis = 'on'; if ~SHOW_FIGS, vis = 'off'; end
td = t/24;
f1 = figure('Color','w','Visible',vis,'Position',[100 100 950 720]); set_light(f1);
tiledlayout(f1, 3, 1, 'TileSpacing','compact');
nexttile; yyaxis left; plot(td, T, 'LineWidth', 1); ylabel('Air temp (C)');
yyaxis right; plot(td, RH, 'LineWidth', 1); ylabel('Humidity (%)'); grid on;
title('Weather seen by the DHT11 (hot spell on days 3-5)');
nexttile; plot(td, 100*sm, 'b', 'LineWidth', 1.3); hold on;
plot(td, 100*sm_t, 'Color', [0.85 0.33 0.1], 'LineWidth', 1.1);
yline(ctrl.on_pct, 'b:', 'Valve ON'); yline(ctrl.off_pct, 'b:', 'Valve OFF');
yline(100*soil.stress, 'r--', 'Plant stress'); yline(100*soil.fc, 'k--', 'Field capacity');
ylabel('Soil moisture (%)'); legend('Sensor control', 'Daily timer', 'Location','southwest'); grid on;
title('Soil moisture: sensor-based control vs fixed timer');
nexttile; stairs(td, valveOn, 'b', 'LineWidth', 1.1); hold on;
stairs(td, 1.6 + valveOn_t, 'Color', [0.85 0.33 0.1], 'LineWidth', 1.1);
yticks([0 1 1.6 2.6]); yticklabels({'off','on','off','on'}); ylim([-0.2 2.9]);
xlabel('Time (days)'); ylabel('Valve'); legend('Sensor control', 'Daily timer'); grid on;
exportgraphics(f1, fullfile(outDir, 'irrigation_week.png'), 'Resolution', 150);

f2 = figure('Color','w','Visible',vis,'Position',[150 150 800 380]); set_light(f2);
win = td >= 3 & td < 3.5;
yyaxis left; plot(td(win)*24 - 72, readings(win), '.', 'MarkerSize', 4); ylabel('Probe ADC reading (0-1023)');
set(gca, 'YDir', 'reverse');
yyaxis right; stairs(td(win)*24 - 72, valveOn(win), 'LineWidth', 1.3); ylim([-0.1 1.5]); ylabel('Valve on');
xlabel('Hour of day 4'); grid on; title('What the Arduino sees: raw ADC reading and valve command (zoom)');
exportgraphics(f2, fullfile(outDir, 'irrigation_adc_zoom.png'), 'Resolution', 150);

%% ---------------------------------------------------------------------
function [sm, valveOn, readings] = run_case(mode, t, dt, ET, pot, soil, valve, adc, ctrl, timer)
    N = numel(t);  sm = zeros(N,1);  valveOn = zeros(N,1);  readings = nan(N,1);
    sm(1) = soil.sm0;  on = false;  next_read = 0;  timer_left = 0;
    mm_per_min = valve.flow / pot.area;              % 1 L over 1 m^2 = 1 mm
    for k = 1:N-1
        tmin = round(t(k)*60);
        if strcmp(mode, 'sensor')
            if tmin >= next_read
                raw = adc.dry - (adc.dry - adc.wet) * sm(k)/soil.sat + adc.noise*randn;
                raw = round(min(max(raw, 0), 1023));
                readings(k) = raw;
                pct = 100 * soil.sat * (adc.dry - raw)/(adc.dry - adc.wet);   % calibration
                if ~on && pct < ctrl.on_pct,  on = true;  end
                if  on && pct > ctrl.off_pct, on = false; end
                if on, next_read = tmin + ctrl.T_water; else, next_read = tmin + ctrl.T_idle; end
            end
        else  % timer
            if abs(mod(t(k), 24) - timer.hour) < dt/2
                timer_left = timer.litres / valve.flow;   % minutes
            end
            on = min(1, timer_left);            % last minute only partly open,
            timer_left = timer_left - on;       % so the dose is exactly timer.litres
        end
        valveOn(k) = on;
        in_mm  = on * mm_per_min * dt*60;
        stressF = min(1, max(0, (sm(k) - soil.wp)/(soil.stress - soil.wp)));   % plant closes stomata when dry
        out_mm = ET(k)*dt*stressF;
        drain  = max(0, sm(k) - soil.fc) * soil.kdrain * dt;
        sm(k+1) = sm(k) + (in_mm - out_mm)/pot.depth - drain;
    end
    valveOn(N) = valveOn(N-1);
end

function set_light(f)
% Force a light figure theme (MATLAB R2025a+ may default to dark mode).
    try, theme(f, 'light'); catch, end
end
