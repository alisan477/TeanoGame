# Teano 3D Drive

A personal Godot 4.8 prototype for driving around a simplified 3D version of Teano, Caserta, Italy.

## Run

Open `project.godot` with Godot 4.8 or newer and run the main scene.

## Controls

- `W` / `Up`: accelerate
- `S` / `Down`: brake and reverse
- `A` / `Left`: steer left
- `D` / `Right`: steer right
- `C`: switch between first-person and chase cameras
- `R`: reset the car

## Prototype Scope

The town is simplified: the included dataset contains 371 road segments and 666 building footprints around central Teano from OpenStreetMap. Terrain is flat, buildings use simple extruded shapes and convex collisions, and the car uses lightweight arcade handling.

Map data © OpenStreetMap contributors, available under the Open Database License 1.0. See https://www.openstreetmap.org/copyright for attribution and license details.
