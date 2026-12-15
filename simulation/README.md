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

**Battery:** with the Uno running all the time, the 2 Ah pack lasts only about **1.5 days**, because the board itself draws ~55 mA. Putting the Uno to sleep between readings (~6 mA average) would stretch this to about **13 days**.

![Week](results/irrigation_week.png)

![ADC zoom](results/irrigation_adc_zoom.png)
