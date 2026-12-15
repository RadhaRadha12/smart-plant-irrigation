# Smart Plant Irrigation System

An Arduino-based irrigation controller that waters a plant only when the soil needs it. A soil-moisture sensor and a temperature/humidity sensor are read by an Arduino Uno, which switches a solenoid water valve through a relay.

![Prototype on the bench](https://lh3.googleusercontent.com/d/13Up8eRdtvRRO3NEiG32g0yNJYPb1j8_l)

**Demo video:** [▶ watch on Google Drive](https://drive.google.com/file/d/13RlVjOWp0-xvFdaN8cGjzUZBD4UMvz1q/view)

## Hardware

| Part | Role |
|---|---|
| Arduino Uno | Reads the sensors and decides when to water |
| Soil-moisture probe + comparator module | Measures how dry the soil is |
| DHT11 | Air temperature and humidity |
| Relay module | Switches the valve from the Arduino pin |
| Solenoid valve | Opens and closes the water line |
| Li-ion battery pack | Power supply |

## How it works

1. The Arduino reads soil moisture and temperature at a fixed interval.
2. When the soil is drier than the set threshold, it turns the relay on and the valve opens.
3. When the soil is wet enough again, the valve closes. Unlike a fixed timer, it waters only when the soil needs it, so it adapts when the weather changes.

## Simulation (added December 2026)

A MATLAB simulation and a Simulink model were added later, in December 2026, and are not part of the original project files. They model a week of soil drying (driven by temperature and humidity, with a hot spell), the soil probe on the Arduino ADC, and the valve logic. Sensor control kept the soil in the healthy range all week with 2.0 L of water, never waterlogging it, while a daily timer set to the right dose used 2.1 L and left the soil waterlogged for about 6 hours. The sensor's real advantage is that it adapts when the weather changes. It also shows the Li-ion pack lasts only ~1.5 days with the Uno always on. Sleep mode barely helps on an Uno board (~2.7 days), while a bare ATmega328P that sleeps would last about 3 months.

![Simulink model](simulation/simulink/results/irrigation_simulink_model.png)

![Irrigation simulation](simulation/results/irrigation_week.png)

Details, results and how to run it: [`simulation/`](simulation/README.md)
