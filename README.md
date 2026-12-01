# vanta-hud

The player HUD for [Vanta Core](https://github.com/Vanta-Core-FiveM/vanta-core).

- **Status rings** above the minimap: health, armour, hunger, thirst and voice. Stress and oxygen appear only when
  they matter; low health, hunger and thirst pulse. Voice lights up while you talk (amber on the radio).
- **Compass** across the top with your heading, street (and crossing street) and area
- **Cash and bank** in the top right, flashing `+$250` / `−$85` when money changes
- **Vehicle panel**: speed, fuel, and seatbelt / cruise control / engine-damage indicators
- **Seatbelt** (`B`): buckled, you can't fly through the windscreen or get out
- **Cruise control** (`Y`): holds your speed until you brake
- **Stress** from shooting and fast driving, with screen shake once it's high; jobs like police and EMS are exempt
- `/hud` hides or shows it

It is drawn with the shared Vanta UI style and needs nothing from the internet: no fonts, frameworks or CDNs.
The rings are placed from the game's own minimap position, so they line up on any resolution and safe-zone setting.

## Requirements

- [vanta-core](https://github.com/Vanta-Core-FiveM/vanta-core)
- Optional: [pma-voice](https://github.com/AvarianKnight/pma-voice) for the voice ring's range and radio colour;
  a fuel resource with a `GetFuel` export (set `Config.FuelResource`)

## Installation

Put this folder in your `resources` directory and add, after `vanta-core`:

```cfg
ensure vanta-hud
```

Settings are in [`config.lua`](config.lua): speed unit, minimap only in vehicles, seatbelt and cruise keys
(turn either off if another resource provides it), stress rules and exempt jobs.

## For other resources

```lua
-- server
exports['vanta-hud']:GainStress(source, 10)
exports['vanta-hud']:RelieveStress(source, 25)
exports['vanta-hud']:SetStress(source, 0)

-- client
local buckled = exports['vanta-hud']:IsSeatbeltOn()
TriggerEvent('vanta-hud:client:SetSeatbelt', true) -- e.g. from a separate seatbelt script
```

Clients can also raise or lower stress with the `vanta-hud:server:GainStress` / `RelieveStress` events (and, while
Vanta Core's QBCore compatibility is on, qb-hud's `hud:server:GainStress` / `RelieveStress`, which qb resources use
for eating, smoking and so on). Because those come from clients, each change is capped and rate-limited
(`Config.StressLimits`).

## Previewing the UI

Open `html/index.html` in a browser, or run `node ../vanta-design/dev-server.js html 5174`: outside the game it
fills in sample data.

## License

GPL-3.0, see [LICENSE](LICENSE). Written for Vanta Core; it does not contain code from qb-hud.
