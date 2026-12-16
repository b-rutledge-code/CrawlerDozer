# Operator HUD

While the local player drives `Base.CrawlerDozer`, the vanilla car dashboard is replaced by a Cat D4H OROPS operator panel (`OperatorDashboard.lua`).

## Layout

Flush-bottom trapezoidal CAT-trimmed housing (`media/ui/crawlerdozer/cd_hud_panel.png`, 580×168):

- **Left dial:** diesel RPM (`0`–`3` ×1000), needle from `getEngineSpeed() / 7000`
- **Center dial:** vanilla fuel gauge textures and fill-side arrow; gear letter above the fuel face
- **Right dial:** MPH crawl speed (`0`–`40`), needle from `abs(getCurrentSpeedKmHour()) / 40` (top crawl sits just under 30)
- **Top-left well:** Engine + Battery
- **Top-right well:** Headlights + `Icon_Radio_Speaker`
- **Left flank:** stacked Raise / Lower blade buttons (`blade_raise.png` / `blade_lower.png`, 50×28 each)
- **Right flank:** ignition cylinder + always-visible winch REEL rocker (reel/stop when hooked; dim until hooked)

## Build

```bash
python3 scripts/build_hud_textures.py
./scripts/deploy.sh
```

Restart the debug client after deploy (vehicle UI + new textures).
