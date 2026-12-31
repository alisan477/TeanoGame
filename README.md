# Teano CE 3D Drive

A personal browser game for driving around a simplified 3D version of Teano, Caserta, Italy. The game uses OpenStreetMap roads, Regione Campania DBGT building footprints and 5 m DTM terrain elevation, and Overture Maps building data as a fallback.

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
- In fly mode: mouse look, `WASD` to move, `Space` up, `Shift` down, click or `G` to throw
- `R`: reset the car
- `T`: advance the time of day by 3 hours
- `G`: throw a grenade from the grenade launcher
- `I`: toggle the inventory panel

On touch devices (phones, tablets), on-screen buttons appear for steering, throttle, brake, handbrake, camera, fly mode, map, time, grenade, and inventory.

## Features

- Arcade driving with terrain following and building collisions
- Destructible buildings with high-speed impacts, debris, and collision removal
- Inventory with a grenade launcher, camera-based aiming, a trajectory preview, and blast-radius building destruction
- Grenade resupply at tour landmarks, plus explosion feedback and fly-mode mouse firing
- Spatial building collisions and distance-based shadow culling for smoother rendering
- Speed-sensitive steering, smooth input, engine braking, and collision bounce
- Engine sound and crash sound effects (Web Audio API)
- Dynamic sun shadows, gradient sky, ACES filmic tone mapping
- Automatic day/night cycle with sunset colors and car headlights at night
- Six procedural facade styles and four terracotta roof styles
- First-person, chase, and creative fly cameras
- Full map with `M` and a minimap
- Five-landmark tour with map markers, distances, and completion tracking
- Real terrain elevation from the Regione Campania 5 m DTM on a 512 × 512 grid
- Lightweight static terrain and road rendering with OSM surface-based asphalt, cobblestone, dirt, gravel, and concrete textures
- Touch controls for phone and tablet browsers
- 524 OpenStreetMap road and path sections with 4,323 segments clipped to the terrain extent, plus 3,344 building footprints with Campania DBGT and Overture fallbacks

## Prototype Scope

The town is simplified. Roads are clipped to the terrain extent, and bridges and tunnels are excluded because the game uses terrain following. Road centerlines and surface tags come from OpenStreetMap, building footprints come from Regione Campania DBGT with Overture Maps fallbacks, and terrain uses the Regione Campania 5 m DTM. Buildings use separate procedural wall and roof textures, not photorealistic textured models. The car uses lightweight arcade handling. Open map catalogs did not provide suitable photorealistic imagery for central Teano; adding that would require your own drone imagery processed with a tool such as OpenDroneMap, or licensed 3D assets.

## Data and licenses

- Road centerlines: OpenStreetMap contributors, available under the Open Database License 1.0. See https://www.openstreetmap.org/copyright.
- Building footprints and terrain: Regione Campania, Cartografia Tecnica Numerica Regionale (CTR), Data Base GeoTopografico (DBGT), and 5 m DTM, survey year 2020, edition 2024, available under CC BY 4.0. See https://sit.regione.campania.it/carta-tecnica-regionale.
- Remaining building footprints, heights, and names: Overture Maps, © Overture Maps Foundation. See https://overturemaps.org/ for dataset and license details.
- Three.js r149 is included under the MIT license. See `vendor/three.min.js`.

TINITALY and Copernicus DEM were evaluated during the map-base review; the regenerated terrain uses the Regione Campania DTM.

See `data/ATTRIBUTION.md` for attribution details.
