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
