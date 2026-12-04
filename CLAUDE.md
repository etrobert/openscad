# CLAUDE.md

OpenSCAD designs for 3D printing on a Bambu Lab A1. Each `.scad` is rendered to
a committed `.stl` (`nix develop --command openscad -o out.stl in.scad`).

## Printer

Bambu Lab A1, 0.4 nozzle, at `192.168.0.101`, serial `03900D613106171`. The LAN
access code is an agenix secret at `/run/agenix/a1-access-code` on tower.

`./print-a1.sh <model.stl|model.3mf> [--plate N] [--start]` slices headlessly,
uploads via FTPS, and starts the print via MQTT. An STL gets OrcaSlicer's 0.12mm
High Quality, PLA Basic, textured plate; a 3MF is sliced by Bambu Studio with
its own settings.

For a model from someone else (usually MakerWorld), keep the author's settings
as much as possible: they are proven to work. Download the 3MF of the chosen
print profile, not the bare STL. MakerWorld downloads need a logged-in browser.

Monitor progress via MQTT topic `device/<serial>/report` (`gcode_state`,
`mc_percent`; the printer's CA cert must be extracted from the TLS handshake and
passed as `--cafile`).

## Magnets

Stock: ~400 Delaga discs 6×2mm (Amazon B0DRNQT85B) — nickel-coated (triple
layer), stated dimensional deviation ±0.2mm on both diameter and thickness, max
working temperature 80°C, no magnet grade published. Grip through an earlobe is
validated. Press-fit pockets for them: Ø6.2 (verified with
`tolerance-test-magnet` in pink PLA at 0.12mm — re-test per filament).
