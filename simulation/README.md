# Irrigation simulation (MATLAB)

> **Added in December 2026.** This simulation was written after the project, to compare control strategies. It is not part of the original project files.

`irrigation_sim.m` simulates one week of the system:

- **Soil:** water in a 25 cm pot (200 mm root zone). It dries through evapotranspiration driven by air temperature, humidity and daylight, and drains when wetter than field capacity.
- **Weather:** day/night temperature and humidity, as the DHT11 would read them, with a hot spell on days 3–5.
- **Sensor:** soil-moisture probe read as a noisy 10-bit Arduino ADC value.
- **Controller (the project's logic):** open the valve through the relay below 25 % moisture, close it above 31 %. Two thresholds stop the relay from chattering. Reads every 10 min, every minute while watering.
- **Baseline:** a timer that waters 0.3 L every morning at 07:00.
- **Battery:** current draw of the Uno, sensors, relay and valve from a 3S 2 Ah Li-ion pack.

Pot, soil, valve and battery values are typical assumptions. They are set at the top of the script.

## Hardware → simulation parameters

There is no schematic for this project, so the table maps the parts used in the build (see the main README) to the simulation.

| Part | Simulation parameter | Source |
|---|---|---|
| Arduino Uno | 10-bit ADC; ~55 mA when awake, ~30 mA asleep (`I_idle`, `I_sleep_uno`) | assumed (board, sensors and relay module at idle) |
| Soil-moisture probe + comparator module | analog reading 870 (dry) to 330 (wet), ±6 counts noise (`adc.*`) | assumed linear |
| DHT11 | temperature and humidity driving evaporation (`T`, `RH`) | weather profile assumed |
| Relay module + solenoid valve | 0.25 L/min drip flow, 0.45 A while open (`valve.flow`, `I_valve`) | assumed |
| Li-ion battery pack | 3S, 11.1 V, 2 Ah (`bat.*`) | assumed |
| Thresholds | on below 25 %, off above 31 % (`ctrl.*`) | chosen for the sim |

## Design changes suggested by the simulation

These are recommendations from the simulation, not tested on the build.

1. **Use two thresholds (hysteresis)**, as the sim does, so the relay doesn't chatter around a single set point.
2. **Swap the Uno for a bare ATmega328P or Pro Mini that sleeps between readings.** Battery life goes from about 1.5 days to about 3 months. An Uno board barely gains from sleep mode.
3. **Power the moisture probe from a digital pin only while reading**, or use a capacitive probe, so it doesn't corrode.
4. **With a gravity-fed tank, use a zero-pressure (direct-acting) solenoid valve.** Common pilot-operated valves need water pressure to open.

## Run it

```matlab
irrigation_sim
```

Plain MATLAB, no toolboxes needed. Tested on MATLAB R2025b. Plots are saved to `results/`.

## Results (7 days)

| | Sensor control | Daily timer |
|---|---|---|
| Water used | **2.0 L** | 3.5 L |
| Hours the plant was water-stressed | 0 | 0 |
| Hours the soil was waterlogged | **0** | 97 |

The sensor-controlled valve opened only 3 times and used about 40 % less water, and still kept the soil in the healthy range through the hot spell. The timer keeps the soil wetter than it can hold, so the extra water drains away.

**Battery:** with the Uno running all the time, the 2 Ah pack lasts only about **1.5 days**, because the board itself draws ~55 mA. Putting the Uno to sleep only helps a little (about **2.7 days**), because its USB chip, regulator and power LED keep drawing ~30 mA. A bare ATmega328P or Pro Mini that sleeps, with the probe powered only while reading, would last about **3 months**.

![Week](results/irrigation_week.png)

![ADC zoom](results/irrigation_adc_zoom.png)

## Model and equations

- **Soil water balance:** `Δθ = (irrigation − ET·Ks − drainage)/root-zone depth`, with all water amounts in mm (1 L on 1 m² = 1 mm). Drainage removes water above field capacity at 8 %/h.
- **Evapotranspiration:** `ET = Kc·(0.05 + 0.20·daylight)·VPD` mm/h, where `VPD = es(T)·(1 − RH/100)` and `es(T) = 0.6108·exp(17.27·T/(T + 237.3))` kPa (Tetens equation). It's a simplified, empirical stand-in for the FAO-56 Penman–Monteith method, scaled to give 4–8 mm/day.
- **Plant stress:** ET is cut linearly between the stress point (18 %) and the wilting point (12 %), as plants close their stomata when the soil is dry.
- **Probe:** reading falls linearly from 870 (dry) to 330 (saturated) with ±6 counts of noise. The Arduino converts it back to moisture with the inverse of that line.
- **Controller:** hysteresis between 25 % and 31 %.

## Limitations

- Real resistive probes are not linear and corrode if kept powered. Power them from a digital pin only while reading, or use a capacitive probe.
- Most cheap 12 V solenoid valves are pilot-operated and need some water pressure (often ~0.02 MPa or more) to open. Fed from a small gravity tank, the system needs a zero-pressure (direct-acting) valve or a small pump.
- No rain, and the pot's water-holding values are typical, not measured.
