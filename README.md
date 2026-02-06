# SunTimes

Native macOS menubar app der viser solopgang, solnedgang, dagslængde og vejrdata.

## Features
- Dagens vejr med temperatur, vind og luftfugtighed (Open-Meteo API)
- Live nedtælling til næste solopgang/solnedgang
- 10-dages forecast med sol-tider og vejrikoner
- Auto GPS-lokation via CoreLocation
- Dansk UI

## Build
```bash
chmod +x build.sh
./build.sh
open build/SunTimes.app
```

Kræver macOS 14+ og Apple Command Line Tools (ingen Xcode nødvendig).
