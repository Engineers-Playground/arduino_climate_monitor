
# Arduino Climate Monitor

A simple cross-platform Flutter application for
visualizing temperature and air humidity measurements
recorded by Arduino on an SD card.

## Features

- CSV file import
- Temperature vs. time graph
- Humidity vs. time graph
- Offline data processing
- Android, iOS and web compatibility



## Dew Point Calculation

The application calculates the dew point temperature using the
Magnus formula, based on the measured air temperature and
relative humidity obtained from Arduino sensors.

### Magnus Formula

$$
T_d = \frac{b \cdot \gamma(T,\varphi)}
{a-\gamma(T,\varphi)}
$$

where:

$$
\gamma(T,\varphi) =
\frac{a \cdot T}{b+T}+\ln(\varphi)
$$

### Parameters

| Symbol | Description | Unit / Value |
|---|---|---|
| $T_d$ | Dew point temperature | °C |
| $T$ | Air temperature | °C |
| $\varphi$ | Relative humidity as a fraction | 0–1 |
| $a$ | Magnus constant | 17.27 |
| $b$ | Magnus constant | 237.7 °C |
| $\ln$ | Natural logarithm | — |

Relative humidity measured by the Arduino sensor is converted
from a percentage into a fraction:

$$
\varphi = \frac{RH}{100}
$$

For example, 60% relative humidity corresponds to
$\varphi = 0.6$.

The Magnus formula is an empirical approximation. Its accuracy
depends on the temperature and humidity range.

### Dart Implementation

```dart
double calculateDewPoint(
  double temperature,
  double humidity,
) {
  const double a = 17.27;
  const double b = 237.7;

  final double phi = humidity / 100;

  final double gamma =
      (a * temperature) / (b + temperature) +
      log(phi);

  return (b * gamma) / (a - gamma);
}
```

## Condensation Risk Assessment

To assess the risk of condensation on the fresco surface,
the application calculates the difference between the measured
fresco surface temperature and the calculated dew point.

$$
\Delta T = T_f - T_d
$$

where:

- $T_f$ — measured fresco surface temperature (°C).
- $T_d$ — calculated dew point temperature (°C).
- $\Delta T$ — temperature difference (°C).

### Critical Thresholds

| Temperature Difference | Classification | Interpretation |
|---|---|---|
| $\Delta T > 3$ °C | Above critical threshold | Surface temperature is above the precautionary margin. |
| $0 < \Delta T \leq 3$ °C | Critical zone | Surface temperature is approaching the dew point. |
| $\Delta T \leq 0$ °C | Condensation risk | Surface temperature is at or below the dew point. |

The 3°C threshold is used as a precautionary safety margin,
while 0°C represents the physical condensation threshold.

### Graph Visualization

The application generates four graphs:

1. Air temperature (°C).
2. Relative air humidity (%).
3. Fresco surface temperature and calculated dew point (°C).
4. Difference between fresco surface temperature and dew point (°C).

The fourth graph includes three lines:

- **Green solid line:** Calculated temperature difference.
- **Black dashed line:** Critical threshold at 3°C.
- **Red dashed line:** Condensation threshold at 0°C.

All calculations are performed locally without requiring
an internet connection or external API.


## Technologies

- Flutter
- Dart
- Arduino
- fl_chart
- file_picker

## CSV Format

timestamp,temperature,humidity

## Installation

flutter pub get

flutter run -d chrome
