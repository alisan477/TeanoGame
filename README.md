# Teano 3D Drive

A personal Godot 4.8 prototype for driving around a simplified 3D version of Teano, Caserta, Italy.

## Run

Open `project.godot` with Godot 4.8 or newer and run the main scene.

## Controls

- `W` / `Up`: accelerate
- `S` / `Down`: brake and reverse
- `A` / `Left`: steer left
- `D` / `Right`: steer right
- `Space`: handbrake
- `C`: switch between first-person and chase cameras
- `M`: open or close the full map
- `F`: exit the car and enter creative fly mode, or return to the car
- In fly mode: mouse look, `WASD` to move, `Space` up, `Shift` down
- `R`: reset the car

## Features

- Procedural windows on building walls
- Five-landmark tour with map markers, distances, and completion tracking

## Prototype Scope

The town is simplified: the included dataset contains 371 road segments and 666 building footprints around central Teano from OpenStreetMap. Terrain elevation comes from Copernicus DEM, buildings use simple extruded shapes and convex collisions, and the car uses lightweight arcade handling.

Map data © OpenStreetMap contributors, available under the Open Database License 1.0. Terrain elevation uses Copernicus DEM. See `data/ATTRIBUTION.md` for attribution and license details.
