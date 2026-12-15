# Irrigation simulation (MATLAB)

> **Added in December 2026.** This simulation was written after the project, to compare control strategies. It is not part of the original project files.

There are two versions of the same model:

- `irrigation_sim.m`: a plain MATLAB script.
- `simulink/irrigation_model.slx`: a **Simulink model** with one block per part of the build (see [Simulink model](#simulink-model) below).

Both use the same values and weather from `irrigation_params.m`. They simulate one week of the system:

- **Soil:** water in a 25 cm pot (200 mm root zone). It dries through evapotranspiration driven by air temperature, humidity and daylight, and drains when wetter than field capacity.
- **Weather:** day/night temperature and humidity, as the DHT11 would read them, with a hot spell on days 3–5.
- **Sensor:** soil-moisture probe read as a noisy 10-bit Arduino ADC value.
- **Controller (the project's logic):** open the valve through the relay below 25 % moisture, close it above 31 %. Two thresholds stop the relay from chattering. Reads every 10 min, every minute while watering.
- **Baseline:** a timer that waters 0.3 L every morning at 07:00.
- **Battery:** current draw of the Uno, sensors, relay and valve from a 3S 2 Ah Li-ion pack.

Pot, soil, valve and battery values are typical assumptions. They are set in `irrigation_params.m`.

## Hardware → simulation parameters

There is no schematic for this project, so the table maps the parts used in the build (see the main README) to the simulation.

| Part | Simulation parameter | Source |
|---|---|---|
| Arduino Uno | 10-bit ADC; ~55 mA when awake, ~30 mA asleep (`I_idle`, `I_sleep_uno`) | assumed (board, sensors and relay module at idle) |
| Soil-moisture probe + comparator module | analog reading 870 (dry) to 330 (wet), ±6 counts noise (`adc.*`) | assumed linear |
| DHT11 | temperature and humidity driving evaporation (`T`, `RH`); read at its 1 °C / 1 % resolution | weather profile assumed; resolution from datasheet |
| Relay module + solenoid valve | 0.25 L/min drip flow, 0.45 A while open (`valve.flow`, `I_valve`) | assumed |
| Li-ion battery pack | 3S, 11.1 V, 2 Ah (`bat.*`) | assumed |
| Thresholds | on below 25 %, off above 31 % (`ctrl.*`) | chosen for the sim |

## Design changes suggested by the simulation

These are recommendations from the simulation, not tested on the build.

1. **Use two thresholds (hysteresis)**, as the sim does, so the relay doesn't chatter around a single set point.
2. **Read the probe faster while watering, or use a slower drip.** At 0.25 L/min the pot gains about 2.5 % moisture per minute, so with one reading a minute the valve shuts off 1–2 % above the 31 % set point (the soil reaches about 33 %). Reading every 10–15 s, or a lower flow, keeps it closer.
3. **Swap the Uno for a bare ATmega328P or Pro Mini that sleeps between readings.** Battery life goes from about 1.5 days to about 3 months. An Uno board barely gains from sleep mode.
4. **Power the moisture probe from a digital pin only while reading**, or use a capacitive probe, so it doesn't corrode.
5. **With a gravity-fed tank, use a zero-pressure (direct-acting) solenoid valve.** Common pilot-operated valves need water pressure to open.

## Run it

```matlab
irrigation_sim               % script version, plain MATLAB
cd simulink
build_irrigation_model       % builds and saves irrigation_model.slx (already in the repo)
run_irrigation_model         % runs the Simulink model and saves its plots
```

The script needs plain MATLAB only; the Simulink model needs Simulink. Tested on MATLAB R2025b. Plots are saved to `results/` and `simulink/results/`.

## Results (7 days)

| | Sensor control | Daily timer |
|---|---|---|
| Water used | **2.0 L** | 2.1 L |
| Hours the plant was water-stressed | 0 | 0 |
| Hours the soil was waterlogged | **0** | 5.8 |

The sensor-controlled valve opened 3 times and kept the soil in the healthy range through the hot spell, without ever making it wetter than it can hold. In this week it used about the same water as a well-set timer. The advantage of the sensor is that it adapts: the timer here was given the right daily dose (0.3 L) for this weather, but a fixed timer has to be set for the hottest days, so it overwaters in cool weather or underwaters in a heatwave.

> **Correction (December 2026):** an earlier version of this page said the timer used 3.5 L and the sensor saved about 40 %. That was a bug in the timer model: it rounded each watering up to whole minutes, so it gave 0.5 L a day instead of 0.3 L. It is fixed now.

**Battery:** with the Uno running all the time, the 2 Ah pack lasts only about **1.5 days**, because the board itself draws ~55 mA. Putting the Uno to sleep only helps a little (about **2.7 days**), because its USB chip, regulator and power LED keep drawing ~30 mA. A bare ATmega328P or Pro Mini that sleeps, with the probe powered only while reading, would last about **3 months**.

![Week](results/irrigation_week.png)

![ADC zoom](results/irrigation_adc_zoom.png)

## Simulink model

![Simulink model](simulink/results/irrigation_simulink_model.png)

Time in the model is in **hours** (one week = 168 h), with a fixed 1-minute step.

| Block | What it is on the real build |
|---|---|
| Air temperature, Air humidity, Evapotranspiration | the weather (same week as the script), looked up against time |
| DHT11 temp/humidity step + read | the DHT11: whole-degree and whole-percent readings, once a minute |
| Pot water balance (MATLAB Function) + Soil moisture integrator | the pot: drip in, evaporation out (cut when the soil is dry), drainage above field capacity |
| Probe slope, Dry reading, Probe and ADC noise, 0-1023 range, 10-bit ADC, analogRead A0 | the soil-moisture probe and the Uno's 10-bit analog input |
| Arduino Uno controller (MATLAB Function) | the sketch's logic: read every 10 min (every minute while watering), convert to %, switch with hysteresis |
| Relay + solenoid valve | the relay module and valve (they switch in milliseconds, so instantly at this time step) |
| Daily timer + Pot water balance (timer) | the same pot watered 0.3 L every day at 07:00, for comparison |
| Water used, Valve current, Uno + sensors current, Charge used (Ah) | water and battery-charge counters |

The Simulink model's soil moisture matches the script to 4 decimal places until the first time the noisy probe reading makes a different decision, which shifts when the valve shuts off by about a minute. In this run that moved the end-of-week watering just past day 7, so the Simulink run shows 2 waterings and 1.5 L instead of 3 and 2.0 L. Timer, stress, waterlogging and battery results are the same (2.1 L, 0 h, 5.8 h, about 1.5 days).

![Simulink results](simulink/results/irrigation_simulink_results.png)

## Model and equations

- **Soil water balance:** `Δθ = (irrigation − ET·Ks − drainage)/root-zone depth`, with all water amounts in mm (1 L on 1 m² = 1 mm). Drainage removes water above field capacity at 8 %/h.
- **Evapotranspiration:** `ET = Kc·(0.05 + 0.20·daylight)·VPD` mm/h, where `VPD = es(T)·(1 − RH/100)` and `es(T) = 0.6108·exp(17.27·T/(T + 237.3))` kPa (Tetens equation). It's a simplified, empirical stand-in for the FAO-56 Penman–Monteith method, scaled to give 4–8 mm/day.
- **Plant stress:** ET is cut linearly between the stress point (18 %) and the wilting point (12 %), as plants close their stomata when the soil is dry.
- **Probe:** reading falls linearly from 870 (dry) to 330 (saturated) with ±6 counts of noise. The Arduino converts it back to moisture with the inverse of that line.
- **Controller:** hysteresis between 25 % and 31 %.
- **Timer baseline:** opens at 07:00 for exactly 0.3 L; the last minute is only partly open, so the dose isn't rounded up.

## Limitations

- Real resistive probes are not linear and corrode if kept powered. Power them from a digital pin only while reading, or use a capacitive probe.
- Most cheap 12 V solenoid valves are pilot-operated and need some water pressure (often ~0.02 MPa or more) to open. Fed from a small gravity tank, the system needs a zero-pressure (direct-acting) valve or a small pump.
- No rain, and the pot's water-holding values are typical, not measured.
- There is no copy of the original Arduino sketch, so the controller logic (thresholds, read intervals) is a reasonable version, not the exact original code. The DHT11 is read and logged but does not change the watering decision.
