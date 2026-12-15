%% Shared parameters for irrigation_sim.m and simulink/irrigation_model.slx (added Dec 2026)
% Not part of the original project. All values are typical assumptions
% (there is no schematic or datasheet data for the pot, soil or valve).
rng(3);

%% Pot and soil (assumed)
pot.area   = 0.05;          % soil surface [m^2] (~25 cm pot)
pot.depth  = 200;           % root-zone depth [mm]
soil.fc    = 0.34;          % field capacity (vol. fraction): above this it drains
soil.wp    = 0.12;          % wilting point
soil.stress= 0.18;          % below this the plant is water-stressed
soil.kdrain= 0.08;          % drainage rate above field capacity [1/h]
soil.sat   = 0.45;          % saturation (probe reads adc.wet here)
soil.sm0   = 0.30;          % starting moisture
Kc         = 1.0;           % crop coefficient

%% Hardware (assumed)
valve.flow   = 0.25;        % drip flow through solenoid valve [L/min]
adc.dry      = 870;         % ADC reading in dry soil (resistive probe)
adc.wet      = 330;         % ADC reading at saturation
adc.noise    = 6;           % ADC noise [counts]
ctrl.on_pct  = 25;          % open valve below this moisture [%]
ctrl.off_pct = 31;          % close valve above this moisture [%]
ctrl.T_idle  = 10;          % sensor read interval when idle [min]
ctrl.T_water = 1;           % read interval while watering [min]
timer.hour   = 7;           % timer baseline: water at 07:00 every day ...
timer.litres = 0.30;        % ... this much water
bat.Ah = 2.0;  bat.V = 11.1;  % 3S Li-ion pack
I_idle = 0.055;  I_valve = 0.45;   % Arduino+sensors, and relay+valve current [A]
I_sleep_uno  = 0.030;  % Uno asleep: the MCU sleeps, but the USB chip, regulator and LED still draw [A]
I_sleep_bare = 0.0005; % bare ATmega328P / Pro Mini asleep, probe powered only while reading [A]

%% Weather: 7 days, 1-minute steps, hot spell on days 3-5
dt  = 1/60;                          % [h]
t   = (0:dt:7*24)';  N = numel(t);
day = floor(t/24);   hr = mod(t, 24);
Tmax = 31 + 7*(day >= 2 & day <= 4);
T   = Tmax - 9 + 9*max(0, sin(pi*(hr - 6)/14)) + 0.3*randn(N,1);   % air temp [C]
RH  = min(95, max(20, 75 - 1.6*(T - 22) + 2*randn(N,1)));         % humidity [%]
sun = max(0, sin(pi*(hr - 6)/13));                                 % daylight factor
% Evapotranspiration [mm/h]: driven by vapour-pressure deficit and sunlight
es  = 0.6108*exp(17.27*T./(T + 237.3));          % saturation vapour pressure [kPa]
VPD = es .* (1 - RH/100);
ET  = Kc * (0.05 + 0.20*sun) .* VPD;              % ~3-8 mm/day

%% One struct for the Simulink MATLAB Function blocks
P = struct('pot', pot, 'soil', soil, 'valve', valve, 'adc', adc, 'ctrl', ctrl, 'timer', timer);
