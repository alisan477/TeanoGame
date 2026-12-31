# Teano CE 3D Drive

A personal browser game for driving around a simplified 3D version of Teano, Caserta, Italy. The game uses OpenStreetMap roads, Overture Maps building footprints and heights, and Copernicus DEM terrain elevation.

## Run

Open `index.html` in a modern desktop browser. The game uses local classic scripts and does not require a build step or a server.

For a local server instead:

```bash
python3 -m http.server 8000
```

Then open `http://localhost:8000/`.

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
- `T`: advance the time of day by 3 hours

On touch devices (phones, tablets), on-screen buttons appear for steering, throttle, brake, handbrake, camera, fly mode, map, and time.

## Features

- Arcade driving with terrain following and building collisions
- Speed-sensitive steering, smooth input, engine braking, and collision bounce
- Engine sound and crash sound effects (Web Audio API)
- Dynamic sun shadows, gradient sky, ACES filmic tone mapping
- Automatic day/night cycle with sunset colors and car headlights at night
- Six procedural facade styles and four terracotta roof styles
- First-person, chase, and creative fly cameras
- Full map with `M` and a minimap
- Five-landmark tour with map markers, distances, and completion tracking
- Real terrain elevation from Copernicus DEM
- Lightweight static terrain and road rendering
- Touch controls for phone and tablet browsers
- 903 OpenStreetMap road segments clipped to the uploaded red-circle boundary and 2,309 Overture Maps building footprints

## Prototype Scope

The town is simplified. Roads outside the uploaded red-circle boundary have been removed; buildings and terrain remain unchanged. Buildings use separate procedural wall and roof textures, not photorealistic textured models. The car uses lightweight arcade handling. Open map catalogs did not provide suitable photorealistic imagery for central Teano; adding that would require your own drone imagery processed with a tool such as OpenDroneMap, or licensed 3D assets.

## Data and licenses

- Map data © OpenStreetMap contributors, available under the Open Database License 1.0. See https://www.openstreetmap.org/copyright.
- Building footprints and heights from Overture Maps, © Overture Maps Foundation. See https://overturemaps.org/ for dataset and license details.
- Terrain elevation from Copernicus DEM. See https://registry.opendata.aws/copernicus-dem/ for dataset and license details.
- Three.js r149 is included under the MIT license. See `vendor/three.min.js`.

See `data/ATTRIBUTION.md` for attribution details.
