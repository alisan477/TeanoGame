(() => {
  const cityData = window.TEANO_CITY;
  const terrainData = window.TEANO_TERRAIN;
  const buildingsData = window.OVERTURE_BUILDINGS;
  const app = document.getElementById('app');
  const loading = document.getElementById('loading');
  const speedElement = document.getElementById('speed');
  const modeElement = document.getElementById('mode');
  const objectiveElement = document.getElementById('objective');
  const messageElement = document.getElementById('message');
  const mapOverlay = document.getElementById('map-overlay');
  const mapCanvas = document.getElementById('map-canvas');
  const minimap = document.getElementById('minimap');

  const renderer = new THREE.WebGLRenderer({ antialias: true });
  renderer.setSize(window.innerWidth, window.innerHeight);
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2));
  app.appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x9fc5e8);
  scene.fog = new THREE.Fog(0x9fc5e8, 800, 4000);

  const firstCamera = new THREE.PerspectiveCamera(75, window.innerWidth / window.innerHeight, 0.05, 5000);
  const chaseCamera = new THREE.PerspectiveCamera(60, window.innerWidth / window.innerHeight, 0.1, 5000);
  const flyCamera = new THREE.PerspectiveCamera(75, window.innerWidth / window.innerHeight, 0.05, 5000);
  scene.add(flyCamera);
  let activeCamera = firstCamera;

  const hemisphere = new THREE.HemisphereLight(0xffffff, 0x445566, 0.8);
  scene.add(hemisphere);
  const sun = new THREE.DirectionalLight(0xffffff, 1.0);
  sun.position.set(-500, 1000, 500);
  scene.add(sun);

  const car = new THREE.Group();
  scene.add(car);
  const keys = {};
  const buildingBounds = [];
  const mapRoads = [];
  const mapBuildings = [];
  const mapBounds = { minX: 0, maxX: 0, minZ: 0, maxZ: 0 };
  let mapReady = false;
  let speed = 0;
  let heading = 0;
  let firstPerson = true;
  let flyMode = false;
  let mapOpen = false;
  let flyYaw = 0;
  let flyPitch = 0;
  const flySpeed = 30;
  let spawnPosition = new THREE.Vector3();
  let spawnHeading = 0;
  let landmarks = [];
  let currentLandmark = 0;
  let objectiveText = '';
  let objectiveDistance = 0;
  let message = '';
  let messageTimer = 0;
  let uiTimer = 0;
  let lastTime = performance.now();

  function clamp(value, min, max) {
    return Math.max(min, Math.min(max, value));
  }

  function lerp(a, b, t) {
    return a + (b - a) * t;
  }

  function moveToward(current, target, maxDelta) {
    if (Math.abs(target - current) <= maxDelta) return target;
    return current + Math.sign(target - current) * maxDelta;
  }

  function sampleHeight(x, z) {
    if (!terrainData.heights || !terrainData.heights.length) return 0;
    const fx = clamp((x - terrainData.min_x) / (terrainData.max_x - terrainData.min_x), 0, 1) * (terrainData.width - 1);
    const fz = clamp((z - terrainData.min_z) / (terrainData.max_z - terrainData.min_z), 0, 1) * (terrainData.height - 1);
    const x0 = Math.floor(fx);
    const z0 = Math.floor(fz);
    const x1 = Math.min(x0 + 1, terrainData.width - 1);
    const z1 = Math.min(z0 + 1, terrainData.height - 1);
    const tx = fx - x0;
    const tz = fz - z0;
    const h00 = terrainData.heights[z0][x0];
    const h10 = terrainData.heights[z0][x1];
    const h01 = terrainData.heights[z1][x0];
    const h11 = terrainData.heights[z1][x1];
    const a = h00 + (h10 - h00) * tx;
    const b = h01 + (h11 - h01) * tx;
    return a + (b - a) * tz;
  }

  const terrainLowColor = new THREE.Color(0x3f6b35);
  const terrainMidColor = new THREE.Color(0x6b7a45);
  const terrainHighColor = new THREE.Color(0x9a9a90);

  function terrainColor(elevation, target) {
    const t = clamp((elevation - terrainData.min_elevation) / Math.max(terrainData.max_elevation - terrainData.min_elevation, 0.001), 0, 1);
    if (t < 0.5) return target.copy(terrainLowColor).lerp(terrainMidColor, t * 2);
    return target.copy(terrainMidColor).lerp(terrainHighColor, (t - 0.5) * 2);
  }

  function addStaticMesh(geometry, material) {
    const mesh = new THREE.Mesh(geometry, material);
    mesh.matrixAutoUpdate = false;
    mesh.updateMatrix();
    scene.add(mesh);
    return mesh;
  }

  function buildTerrain() {
    const positions = [];
    const colors = [];
    const indices = [];
    const color = new THREE.Color();
    for (let row = 0; row < terrainData.height; row++) {
      for (let col = 0; col < terrainData.width; col++) {
        const x = lerp(terrainData.min_x, terrainData.max_x, col / (terrainData.width - 1));
        const z = lerp(terrainData.min_z, terrainData.max_z, row / (terrainData.height - 1));
        const h = terrainData.heights[row][col];
        positions.push(x, h, z);
        terrainColor(h, color);
        colors.push(color.r, color.g, color.b);
      }
    }
    for (let row = 0; row < terrainData.height - 1; row++) {
      for (let col = 0; col < terrainData.width - 1; col++) {
        const a = row * terrainData.width + col;
        const b = a + 1;
        const c = a + terrainData.width;
        const d = c + 1;
        indices.push(a, c, b, b, c, d);
      }
    }
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
    geometry.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
    geometry.setIndex(indices);
    geometry.computeVertexNormals();
    const material = new THREE.MeshLambertMaterial({ vertexColors: true });
    addStaticMesh(geometry, material);
  }

  function roadWidth(type) {
    if (['motorway', 'trunk', 'primary'].includes(type)) return 9;
    if (type === 'secondary') return 8;
    if (['tertiary', 'tertiary_link'].includes(type)) return 7;
    if (['residential', 'unclassified', 'living_street'].includes(type)) return 6;
    if (type === 'service') return 4;
    return 5;
  }

  function roadColor(type) {
    if (['motorway', 'trunk', 'primary'].includes(type)) return new THREE.Color(0x3b3b3b);
    if (['secondary', 'tertiary', 'tertiary_link'].includes(type)) return new THREE.Color(0x484848);
    return new THREE.Color(0x565656);
  }

  function addRoadQuad(positions, colors, indices, a, b, width, yOffset, color) {
    const dx = b[0] - a[0];
    const dz = b[1] - a[1];
    const length = Math.hypot(dx, dz);
    if (length < 0.001) return;
    const dirX = dx / length;
    const dirZ = dz / length;
    const perpX = -dirZ * width * 0.5;
    const perpZ = dirX * width * 0.5;
    const a0 = [a[0] + perpX, a[1] + perpZ];
    const a1 = [a[0] - perpX, a[1] - perpZ];
    const b0 = [b[0] + perpX, b[1] + perpZ];
    const b1 = [b[0] - perpX, b[1] - perpZ];
    const ya = sampleHeight(a[0], a[1]) + yOffset;
    const yb = sampleHeight(b[0], b[1]) + yOffset;
    const base = positions.length / 3;
    const vertices = [
      [a0[0], ya, a0[1]],
      [a1[0], ya, a1[1]],
      [b0[0], yb, b0[1]],
      [b1[0], yb, b1[1]]
    ];
    for (const vertex of vertices) {
      positions.push(vertex[0], vertex[1], vertex[2]);
      colors.push(color.r, color.g, color.b);
    }
    indices.push(base, base + 1, base + 2, base + 1, base + 3, base + 2);
  }

  function buildRoads() {
    const positions = [];
    const colors = [];
    const indices = [];
    const shoulderColor = new THREE.Color(0x8d8d8d);
    for (const road of cityData.roads) {
      const width = roadWidth(road.type);
      const color = roadColor(road.type);
      for (let i = 0; i < road.points.length - 1; i++) {
        const a = road.points[i];
        const b = road.points[i + 1];
        addRoadQuad(positions, colors, indices, a, b, width + 2, 0.02, shoulderColor);
        addRoadQuad(positions, colors, indices, a, b, width, 0.05, color);
      }
    }
    const geometry = new THREE.BufferGeometry();
    geometry.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
    geometry.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
    geometry.setIndex(indices);
    geometry.computeVertexNormals();
    const material = new THREE.MeshLambertMaterial({ vertexColors: true, side: THREE.DoubleSide });
    addStaticMesh(geometry, material);
  }

  function createFacadeTexture() {
    const canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 256;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#eee9df';
    ctx.fillRect(0, 0, 256, 256);
    for (let i = 0; i < 900; i++) {
      const x = (i * 73) % 256;
      const y = (i * 151) % 256;
      const shade = 205 + (i % 30);
      ctx.fillStyle = `rgba(${shade},${shade - 5},${shade - 12},0.16)`;
      ctx.fillRect(x, y, 2, 2);
    }
    ctx.fillStyle = 'rgba(120,110,95,0.16)';
    ctx.fillRect(0, 124, 256, 3);
    for (let row = 0; row < 2; row++) {
      for (let col = 0; col < 2; col++) {
        const x = 36 + col * 128;
        const y = 28 + row * 128;
        ctx.fillStyle = '#f7f4ec';
        ctx.fillRect(x - 5, y - 5, 62, 82);
        ctx.fillStyle = '#6f7f68';
        ctx.fillRect(x - 14, y, 10, 70);
        ctx.fillRect(x + 52, y, 10, 70);
        const glass = ctx.createLinearGradient(x, y, x + 52, y + 70);
        glass.addColorStop(0, '#426078');
        glass.addColorStop(1, '#172b3d');
        ctx.fillStyle = glass;
        ctx.fillRect(x, y, 52, 70);
        ctx.fillStyle = '#f7f4ec';
        ctx.fillRect(x + 24, y, 4, 70);
        ctx.fillRect(x, y + 32, 52, 4);
        ctx.fillStyle = '#d8d0c2';
        ctx.fillRect(x - 8, y + 72, 68, 7);
        ctx.fillRect(x - 8, y - 10, 68, 5);
      }
    }
    const texture = new THREE.CanvasTexture(canvas);
    texture.wrapS = THREE.RepeatWrapping;
    texture.wrapT = THREE.RepeatWrapping;
    texture.repeat.set(0.125, 0.125);
    texture.anisotropy = 8;
    return texture;
  }

  function createRoofTexture() {
    const canvas = document.createElement('canvas');
    canvas.width = 128;
    canvas.height = 128;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#d8d8d8';
    ctx.fillRect(0, 0, 128, 128);
    for (let row = 0; row < 8; row++) {
      const y = row * 16;
      for (let col = -1; col < 9; col++) {
        const x = col * 16 + (row % 2) * 8;
        const shade = 190 + ((row * 7 + col * 13 + 35) % 35);
        ctx.fillStyle = `rgb(${shade},${shade},${shade})`;
        ctx.fillRect(x + 1, y + 1, 14, 14);
        ctx.fillStyle = 'rgba(70,70,70,0.35)';
        ctx.fillRect(x, y, 16, 2);
        ctx.fillRect(x, y, 2, 16);
      }
    }
    const texture = new THREE.CanvasTexture(canvas);
    texture.wrapS = THREE.RepeatWrapping;
    texture.wrapT = THREE.RepeatWrapping;
    texture.repeat.set(0.2, 0.2);
    texture.anisotropy = 8;
    return texture;
  }

  function mergeGeometries(geometries) {
    const positions = [];
    const normals = [];
    const colors = [];
    const uvs = [];
    for (const geometry of geometries) {
      const position = geometry.attributes.position.array;
      const normal = geometry.attributes.normal ? geometry.attributes.normal.array : null;
      const color = geometry.attributes.color.array;
      const uv = geometry.attributes.uv ? geometry.attributes.uv.array : null;
      for (let i = 0; i < position.length; i++) positions.push(position[i]);
      if (normal) {
        for (let i = 0; i < normal.length; i++) normals.push(normal[i]);
      }
      for (let i = 0; i < color.length; i++) colors.push(color[i]);
      if (uv) {
        for (let i = 0; i < uv.length; i++) uvs.push(uv[i]);
      }
    }
    const merged = new THREE.BufferGeometry();
    merged.setAttribute('position', new THREE.Float32BufferAttribute(positions, 3));
    if (normals.length) {
      merged.setAttribute('normal', new THREE.Float32BufferAttribute(normals, 3));
    } else {
      merged.computeVertexNormals();
    }
    merged.setAttribute('color', new THREE.Float32BufferAttribute(colors, 3));
    if (uvs.length) merged.setAttribute('uv', new THREE.Float32BufferAttribute(uvs, 2));
    return merged;
  }

  function splitGeometryByNormal(geometry) {
    const walls = { position: [], normal: [], color: [], uv: [] };
    const roofs = { position: [], normal: [], color: [], uv: [] };
    const position = geometry.attributes.position;
    const normal = geometry.attributes.normal;
    const color = geometry.attributes.color;
    const uv = geometry.attributes.uv;
    for (let i = 0; i < position.count; i += 3) {
      const normalY = (normal.getY(i) + normal.getY(i + 1) + normal.getY(i + 2)) / 3;
      const target = Math.abs(normalY) > 0.5 ? roofs : walls;
      for (let j = 0; j < 3; j++) {
        const index = i + j;
        target.position.push(position.getX(index), position.getY(index), position.getZ(index));
        target.normal.push(normal.getX(index), normal.getY(index), normal.getZ(index));
        target.color.push(color.getX(index), color.getY(index), color.getZ(index));
        if (uv) target.uv.push(uv.getX(index), uv.getY(index));
      }
    }
    function toGeometry(data) {
      if (!data.position.length) return null;
      const result = new THREE.BufferGeometry();
      result.setAttribute('position', new THREE.Float32BufferAttribute(data.position, 3));
      result.setAttribute('normal', new THREE.Float32BufferAttribute(data.normal, 3));
      result.setAttribute('color', new THREE.Float32BufferAttribute(data.color, 3));
      if (data.uv.length) result.setAttribute('uv', new THREE.Float32BufferAttribute(data.uv, 2));
      return result;
    }
    return { walls: toGeometry(walls), roofs: toGeometry(roofs) };
  }

  function buildBuildings() {
    const wallGeometries = [];
    const roofGeometries = [];
    const wallPalette = [0xd9c7a3, 0xc9b18a, 0xe0d2b4, 0xbfa58a];
    const roofPalette = [0xb56a4a, 0x9e5944, 0xc07a56, 0x8f4f3f];
    buildingsData.forEach((building, index) => {
      const points = building.points;
      if (points.length < 4) return;
      let minX = Infinity;
      let maxX = -Infinity;
      let minZ = Infinity;
      let maxZ = -Infinity;
      let base = Infinity;
      let maxTerrain = -Infinity;
      const shape = new THREE.Shape();
      points.forEach((point, pointIndex) => {
        minX = Math.min(minX, point[0]);
        maxX = Math.max(maxX, point[0]);
        minZ = Math.min(minZ, point[1]);
        maxZ = Math.max(maxZ, point[1]);
        const elevation = sampleHeight(point[0], point[1]);
        base = Math.min(base, elevation);
        maxTerrain = Math.max(maxTerrain, elevation);
        const x = point[0];
        const y = -point[1];
        if (pointIndex === 0) shape.moveTo(x, y);
        else shape.lineTo(x, y);
      });
      const first = points[0];
      const last = points[points.length - 1];
      if (first[0] !== last[0] || first[1] !== last[1]) shape.lineTo(first[0], -first[1]);
      base -= 0.5;
      const actualHeight = building.height + Math.max(0, maxTerrain - (base + 0.5));
      let geometry = new THREE.ExtrudeGeometry(shape, { depth: actualHeight, bevelEnabled: false, steps: 1 });
      geometry.rotateX(-Math.PI / 2);
      geometry.translate(0, base, 0);
      if (geometry.index) geometry = geometry.toNonIndexed();
      if (!geometry.attributes.normal) geometry.computeVertexNormals();
      const count = geometry.attributes.position.count;
      const normals = geometry.attributes.normal;
      const wallColor = new THREE.Color(wallPalette[index % wallPalette.length]);
      const roofColor = new THREE.Color(roofPalette[index % roofPalette.length]);
      const colors = new Float32Array(count * 3);
      for (let i = 0; i < count; i++) {
        const color = Math.abs(normals.getY(i)) > 0.5 ? roofColor : wallColor;
        colors[i * 3] = color.r;
        colors[i * 3 + 1] = color.g;
        colors[i * 3 + 2] = color.b;
      }
      geometry.setAttribute('color', new THREE.BufferAttribute(colors, 3));
      const { walls, roofs } = splitGeometryByNormal(geometry);
      if (walls) wallGeometries.push(walls);
      if (roofs) roofGeometries.push(roofs);
      buildingBounds.push({ minX, maxX, minZ, maxZ });
    });
    if (wallGeometries.length) {
      const material = new THREE.MeshLambertMaterial({
        vertexColors: true,
        map: createFacadeTexture(),
        side: THREE.DoubleSide
      });
      addStaticMesh(mergeGeometries(wallGeometries), material);
    }
    if (roofGeometries.length) {
      const material = new THREE.MeshLambertMaterial({
        vertexColors: true,
        map: createRoofTexture(),
        side: THREE.DoubleSide
      });
      addStaticMesh(mergeGeometries(roofGeometries), material);
    }
  }

  function buildCar() {
    const bodyMaterial = new THREE.MeshStandardMaterial({ color: 0xc0392b, roughness: 0.7, metalness: 0.15 });
    const darkMaterial = new THREE.MeshStandardMaterial({ color: 0x20242c, roughness: 0.7 });
    const wheelMaterial = new THREE.MeshStandardMaterial({ color: 0x151515, roughness: 0.9 });
    const rimMaterial = new THREE.MeshStandardMaterial({ color: 0xa0a0a0, roughness: 0.5, metalness: 0.4 });
    function box(width, height, depth, x, y, z, material) {
      const mesh = new THREE.Mesh(new THREE.BoxGeometry(width, height, depth), material);
      mesh.position.set(x, y, z);
      car.add(mesh);
    }
    box(1.8, 0.6, 4, 0, 0.65, 0, bodyMaterial);
    box(1.7, 0.25, 1, 0, 0.9, -1.4, bodyMaterial);
    box(1.5, 0.65, 1.8, 0, 1.15, 0.2, darkMaterial);
    box(1.55, 0.12, 1.9, 0, 1.52, 0.2, bodyMaterial);
    box(1.4, 0.18, 0.35, 0, 1.05, -0.75, darkMaterial);
    for (const x of [-0.95, 0.95]) {
      for (const z of [-1.3, 1.3]) {
        const wheel = new THREE.Mesh(new THREE.CylinderGeometry(0.35, 0.35, 0.25, 12), wheelMaterial);
        wheel.rotation.z = Math.PI / 2;
        wheel.position.set(x, 0.35, z);
        car.add(wheel);
        const rim = new THREE.Mesh(new THREE.CylinderGeometry(0.18, 0.18, 0.27, 12), rimMaterial);
        rim.rotation.z = Math.PI / 2;
        rim.position.set(x, 0.35, z);
        car.add(rim);
      }
    }
    for (const x of [-0.6, 0.6]) {
      const headlight = new THREE.Mesh(new THREE.SphereGeometry(0.1, 12, 6), new THREE.MeshBasicMaterial({ color: 0xfff3b0 }));
      headlight.position.set(x, 0.75, -2.02);
      car.add(headlight);
      const taillight = new THREE.Mesh(new THREE.SphereGeometry(0.08, 12, 6), new THREE.MeshBasicMaterial({ color: 0xff4d4d }));
      taillight.position.set(x, 0.75, 2.02);
      car.add(taillight);
    }
    car.add(firstCamera);
    firstCamera.position.set(0, 1.65, -1.1);
    car.add(chaseCamera);
    chaseCamera.position.set(0, 4, 8);
    chaseCamera.rotation.x = -0.25;
  }

  function collides(x, z, radius = 1.2) {
    for (const bounds of buildingBounds) {
      if (x > bounds.minX - radius && x < bounds.maxX + radius && z > bounds.minZ - radius && z < bounds.maxZ + radius) return true;
    }
    return false;
  }

  function isSpawnClear(midpoint, direction) {
    for (const distance of [0, 4, 8, 16, 24, 32]) {
      const x = midpoint[0] + direction[0] * distance;
      const z = midpoint[1] + direction[1] * distance;
      if (collides(x, z, 2)) return false;
    }
    return true;
  }

  function computeSpawn() {
    const candidates = [];
    for (const road of cityData.roads) {
      const points = road.points;
      for (let i = 0; i < points.length - 1; i++) {
        const a = points[i];
        const b = points[i + 1];
        const dx = b[0] - a[0];
        const dz = b[1] - a[1];
        const length = Math.hypot(dx, dz);
        if (length < 20) continue;
        const midpoint = [(a[0] + b[0]) / 2, (a[1] + b[1]) / 2];
        candidates.push({ distance: midpoint[0] * midpoint[0] + midpoint[1] * midpoint[1], midpoint, direction: [dx / length, dz / length] });
      }
    }
    candidates.sort((a, b) => a.distance - b.distance);
    let chosen = candidates[0];
    for (const candidate of candidates.slice(0, 100)) {
      if (isSpawnClear(candidate.midpoint, candidate.direction)) {
        chosen = candidate;
        break;
      }
      const reversed = [-candidate.direction[0], -candidate.direction[1]];
      if (isSpawnClear(candidate.midpoint, reversed)) {
        chosen = { ...candidate, direction: reversed };
        break;
      }
    }
    spawnPosition = new THREE.Vector3(chosen.midpoint[0], sampleHeight(chosen.midpoint[0], chosen.midpoint[1]), chosen.midpoint[1]);
    spawnHeading = Math.atan2(-chosen.direction[0], -chosen.direction[1]);
    car.position.copy(spawnPosition);
    heading = spawnHeading;
    car.rotation.y = heading;
  }

  function updateCar(dt) {
    const throttle = keys.KeyW || keys.ArrowUp ? 1 : 0;
    const brake = keys.KeyS || keys.ArrowDown ? 1 : 0;
    let steer = 0;
    if (keys.KeyA || keys.ArrowLeft) steer -= 1;
    if (keys.KeyD || keys.ArrowRight) steer += 1;
    const handbrake = !!keys.Space;
    if (handbrake) {
      speed = moveToward(speed, 0, 25 * dt);
    } else {
      if (throttle) speed += 12 * dt;
      if (brake) speed -= 18 * dt;
      if (!throttle && !brake) speed = moveToward(speed, 0, 4 * dt);
    }
    speed = clamp(speed, -8, 30);
    if (Math.abs(speed) > 0.1 && Math.abs(steer) > 0.01) {
      const direction = speed >= 0 ? 1 : -1;
      const turnRate = handbrake ? 2 : 1.2;
      heading -= steer * dt * turnRate * clamp(Math.abs(speed) / 10, 0, 1) * direction;
    }
    car.rotation.y = heading;
    const forward = new THREE.Vector3(-Math.sin(heading), 0, -Math.cos(heading));
    const next = car.position.clone().addScaledVector(forward, speed * dt);
    next.y = sampleHeight(next.x, next.z);
    if (!collides(next.x, next.z)) {
      car.position.copy(next);
    } else {
      speed = moveToward(speed, 0, 25 * dt);
    }
    car.position.y = sampleHeight(car.position.x, car.position.z);
    const ratio = clamp(Math.abs(speed) / 30, 0, 1);
    firstCamera.fov = lerp(75, 85, ratio);
    chaseCamera.fov = lerp(60, 70, ratio);
    firstCamera.updateProjectionMatrix();
    chaseCamera.updateProjectionMatrix();
  }

  function updateFlyRotation() {
    const direction = new THREE.Vector3(
      -Math.sin(flyYaw) * Math.cos(flyPitch),
      Math.sin(flyPitch),
      -Math.cos(flyYaw) * Math.cos(flyPitch)
    );
    flyCamera.lookAt(flyCamera.position.clone().add(direction));
  }

  function updateFly(dt) {
    const forward = new THREE.Vector3(-Math.sin(flyYaw), 0, -Math.cos(flyYaw));
    const right = new THREE.Vector3().crossVectors(forward, new THREE.Vector3(0, 1, 0)).normalize();
    const move = new THREE.Vector3();
    if (keys.KeyW || keys.ArrowUp) move.add(forward);
    if (keys.KeyS || keys.ArrowDown) move.sub(forward);
    if (keys.KeyD || keys.ArrowRight) move.add(right);
    if (keys.KeyA || keys.ArrowLeft) move.sub(right);
    if (keys.Space) move.y += 1;
    if (keys.ShiftLeft || keys.ShiftRight) move.y -= 1;
    if (move.lengthSq() > 0) flyCamera.position.addScaledVector(move.normalize(), flySpeed * dt);
    flyCamera.position.x = clamp(flyCamera.position.x, terrainData.min_x, terrainData.max_x);
    flyCamera.position.z = clamp(flyCamera.position.z, terrainData.min_z, terrainData.max_z);
    flyCamera.position.y = clamp(flyCamera.position.y, sampleHeight(flyCamera.position.x, flyCamera.position.z) + 0.5, 1000);
    updateFlyRotation();
  }

  function enterFly() {
    flyMode = true;
    speed = 0;
    flyCamera.position.copy(car.position).add(new THREE.Vector3(0, 1.6, 0));
    flyYaw = heading;
    flyPitch = 0;
    activeCamera = flyCamera;
    document.body.requestPointerLock();
    updateFlyRotation();
    updateHUD();
  }

  function exitFly() {
    flyMode = false;
    activeCamera = firstPerson ? firstCamera : chaseCamera;
    document.exitPointerLock();
    updateHUD();
  }

  function toggleFly() {
    if (flyMode) exitFly();
    else enterFly();
  }

  function toggleCamera() {
    if (flyMode) return;
    firstPerson = !firstPerson;
    activeCamera = firstPerson ? firstCamera : chaseCamera;
    updateHUD();
  }

  function resetCar() {
    car.position.copy(spawnPosition);
    heading = spawnHeading;
    speed = 0;
    car.rotation.y = heading;
    firstCamera.fov = 75;
    chaseCamera.fov = 60;
    firstCamera.updateProjectionMatrix();
    chaseCamera.updateProjectionMatrix();
    updateHUD();
  }

  function setupMapData() {
    mapRoads.length = 0;
    mapBuildings.length = 0;
    let minX = Infinity;
    let maxX = -Infinity;
    let minZ = Infinity;
    let maxZ = -Infinity;
    for (const road of cityData.roads) {
      mapRoads.push(road.points);
      for (const point of road.points) {
        minX = Math.min(minX, point[0]);
        maxX = Math.max(maxX, point[0]);
        minZ = Math.min(minZ, point[1]);
        maxZ = Math.max(maxZ, point[1]);
      }
    }
    for (const building of buildingsData) mapBuildings.push(building.points);
    mapBounds.minX = minX;
    mapBounds.maxX = maxX;
    mapBounds.minZ = minZ;
    mapBounds.maxZ = maxZ;
    mapReady = true;
  }

  function drawFullMap() {
    mapCanvas.width = window.innerWidth;
    mapCanvas.height = window.innerHeight;
    const ctx = mapCanvas.getContext('2d');
    ctx.fillStyle = 'rgba(0,0,0,0.88)';
    ctx.fillRect(0, 0, mapCanvas.width, mapCanvas.height);
    const rect = { x: window.innerWidth * 0.08, y: window.innerHeight * 0.10, w: window.innerWidth * 0.84, h: window.innerHeight * 0.78 };
    ctx.fillStyle = '#182430';
    ctx.fillRect(rect.x, rect.y, rect.w, rect.h);
    ctx.strokeStyle = 'rgba(255,255,255,0.5)';
    ctx.lineWidth = 2;
    ctx.strokeRect(rect.x, rect.y, rect.w, rect.h);
    if (!mapReady) return;
    const worldWidth = Math.max(mapBounds.maxX - mapBounds.minX, 1);
    const worldHeight = Math.max(mapBounds.maxZ - mapBounds.minZ, 1);
    const scale = Math.min(rect.w / worldWidth, rect.h / worldHeight) * 0.92;
    const offsetX = rect.x + (rect.w - worldWidth * scale) / 2 - mapBounds.minX * scale;
    const offsetY = rect.y + (rect.h - worldHeight * scale) / 2 - mapBounds.minZ * scale;
    const project = (x, z) => [x * scale + offsetX, z * scale + offsetY];
    ctx.fillStyle = '#3a3a3a';
    for (const outline of mapBuildings) {
      ctx.beginPath();
      outline.forEach((point, index) => {
        const [x, y] = project(point[0], point[1]);
        if (index === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      });
      ctx.closePath();
      ctx.fill();
    }
    ctx.strokeStyle = '#c0c0c0';
    ctx.lineWidth = 2;
    for (const road of mapRoads) {
      ctx.beginPath();
      road.forEach((point, index) => {
        const [x, y] = project(point[0], point[1]);
        if (index === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      });
      ctx.stroke();
    }
    const carPoint = project(car.position.x, car.position.z);
    ctx.fillStyle = '#ff4d4d';
    ctx.beginPath();
    ctx.arc(carPoint[0], carPoint[1], 8, 0, Math.PI * 2);
    ctx.fill();
    if (flyMode) {
      const playerPoint = project(flyCamera.position.x, flyCamera.position.z);
      ctx.fillStyle = '#63e6ff';
      ctx.beginPath();
      ctx.arc(playerPoint[0], playerPoint[1], 8, 0, Math.PI * 2);
      ctx.fill();
    }
    for (const landmark of landmarks) {
      if (landmark.visited) continue;
      const point = project(landmark.position.x, landmark.position.z);
      ctx.fillStyle = '#ffd166';
      ctx.beginPath();
      ctx.arc(point[0], point[1], 6, 0, Math.PI * 2);
      ctx.fill();
    }
    ctx.fillStyle = '#fff';
    ctx.font = '16px Arial';
    ctx.fillText('Red: car   Blue: you   Yellow: tour', rect.x + 12, rect.y + 24);
  }

  function drawMinimap() {
    const ctx = minimap.getContext('2d');
    ctx.clearRect(0, 0, minimap.width, minimap.height);
    ctx.fillStyle = 'rgba(0,0,0,0.55)';
    ctx.fillRect(0, 0, minimap.width, minimap.height);
    if (!mapReady) return;
    const worldWidth = Math.max(mapBounds.maxX - mapBounds.minX, 1);
    const worldHeight = Math.max(mapBounds.maxZ - mapBounds.minZ, 1);
    const scale = Math.min(200 / worldWidth, 200 / worldHeight);
    const offsetX = 10 - mapBounds.minX * scale;
    const offsetY = 10 - mapBounds.minZ * scale;
    const project = (x, z) => [x * scale + offsetX, z * scale + offsetY];
    ctx.strokeStyle = 'rgba(200,200,200,0.8)';
    ctx.lineWidth = 1;
    for (const road of mapRoads) {
      ctx.beginPath();
      road.forEach((point, index) => {
        const [x, y] = project(point[0], point[1]);
        if (index === 0) ctx.moveTo(x, y);
        else ctx.lineTo(x, y);
      });
      ctx.stroke();
    }
    const carPoint = project(car.position.x, car.position.z);
    ctx.fillStyle = '#ff4d4d';
    ctx.beginPath();
    ctx.arc(carPoint[0], carPoint[1], 5, 0, Math.PI * 2);
    ctx.fill();
    if (flyMode) {
      const playerPoint = project(flyCamera.position.x, flyCamera.position.z);
      ctx.fillStyle = '#63e6ff';
      ctx.beginPath();
      ctx.arc(playerPoint[0], playerPoint[1], 4, 0, Math.PI * 2);
      ctx.fill();
    }
    for (const landmark of landmarks) {
      if (landmark.visited) continue;
      const point = project(landmark.position.x, landmark.position.z);
      ctx.fillStyle = '#ffd166';
      ctx.beginPath();
      ctx.arc(point[0], point[1], 3, 0, Math.PI * 2);
      ctx.fill();
    }
  }

  function toggleMap() {
    mapOpen = !mapOpen;
    mapOverlay.classList.toggle('visible', mapOpen);
    if (mapOpen) {
      document.exitPointerLock();
      drawFullMap();
    } else if (flyMode) {
      document.body.requestPointerLock();
    }
  }

  function setupLandmarks() {
    const special = /church|chapel|cathedral|station|hospital|town hall|castle|palace|municipal/i;
    const named = buildingsData.filter(building => building.name);
    const chosen = named.filter(building => special.test(building.name)).slice(0, 5);
    if (chosen.length < 5) {
      const rest = named.filter(building => !chosen.includes(building)).sort((a, b) => {
        const aCenter = a.points.reduce((sum, point) => sum + point[0] * point[0] + point[1] * point[1], 0);
        const bCenter = b.points.reduce((sum, point) => sum + point[0] * point[0] + point[1] * point[1], 0);
        return aCenter - bCenter;
      });
      for (const building of rest) {
        if (chosen.length >= 5) break;
        chosen.push(building);
      }
    }
    for (const building of chosen) addLandmark(building);
    if (landmarks.length) objectiveText = landmarks[0].name;
  }

  function addLandmark(building) {
    let centerX = 0;
    let centerZ = 0;
    for (const point of building.points) {
      centerX += point[0];
      centerZ += point[1];
    }
    centerX /= building.points.length;
    centerZ /= building.points.length;
    const base = sampleHeight(centerX, centerZ);
    const beamHeight = building.height + 4;
    const group = new THREE.Group();
    group.position.set(centerX, base, centerZ);
    const material = new THREE.MeshBasicMaterial({ color: 0xffd166 });
    const beam = new THREE.Mesh(new THREE.CylinderGeometry(0.15, 0.15, beamHeight, 8), material);
    beam.position.y = beamHeight / 2;
    group.add(beam);
    const sphere = new THREE.Mesh(new THREE.SphereGeometry(0.6, 12, 6), material);
    sphere.position.y = beamHeight;
    group.add(sphere);
    scene.add(group);
    landmarks.push({
      name: building.name || `Landmark ${landmarks.length + 1}`,
      position: group.position.clone(),
      visited: false,
      material
    });
  }

  function updateLandmarks() {
    if (!landmarks.length) return;
    if (currentLandmark >= landmarks.length) {
      objectiveText = 'TOUR COMPLETE';
      objectiveDistance = 0;
      return;
    }
    const landmark = landmarks[currentLandmark];
    const player = flyMode ? flyCamera.position : car.position;
    objectiveDistance = Math.hypot(player.x - landmark.position.x, player.z - landmark.position.z);
    objectiveText = landmark.name;
    if (objectiveDistance <= 25) {
      landmark.visited = true;
      landmark.material.color.set(0x70e000);
      currentLandmark++;
      if (currentLandmark >= landmarks.length) {
        message = 'TOUR COMPLETE!';
        messageTimer = 4;
        objectiveText = 'TOUR COMPLETE';
        objectiveDistance = 0;
      } else {
        message = `VISITED: ${landmark.name}`;
        messageTimer = 2;
      }
    }
  }

  function updateHUD() {
    speedElement.textContent = `${Math.round(flyMode ? 0 : Math.abs(speed) * 3.6)} KM/H`;
    modeElement.textContent = flyMode ? 'FLY MODE' : (firstPerson ? 'FIRST PERSON' : 'CHASE CAMERA');
    if (currentLandmark >= landmarks.length) {
      objectiveElement.textContent = 'TOUR COMPLETE!';
    } else {
      objectiveElement.textContent = `TOUR: ${objectiveText} - ${Math.round(objectiveDistance)} m`;
    }
    messageElement.textContent = messageTimer > 0 ? message : '';
  }

  function onKeyDown(event) {
    keys[event.code] = true;
    if (['Space', 'ArrowUp', 'ArrowDown', 'ArrowLeft', 'ArrowRight'].includes(event.code)) event.preventDefault();
    if (event.repeat) return;
    if (event.code === 'KeyM') {
      toggleMap();
    } else if (event.code === 'KeyF' && !mapOpen) {
      toggleFly();
    } else if (event.code === 'Escape') {
      if (mapOpen) toggleMap();
      else if (flyMode) exitFly();
    } else if (event.code === 'KeyC' && !flyMode && !mapOpen) {
      toggleCamera();
    } else if (event.code === 'KeyR' && !flyMode && !mapOpen) {
      resetCar();
    }
  }

  function onKeyUp(event) {
    keys[event.code] = false;
  }

  function onMouseMove(event) {
    if (flyMode && !mapOpen && document.pointerLockElement) {
      flyYaw -= event.movementX * 0.002;
      flyPitch = clamp(flyPitch - event.movementY * 0.002, -1.45, 1.45);
      updateFlyRotation();
    }
  }

  function onResize() {
    renderer.setSize(window.innerWidth, window.innerHeight);
    for (const camera of [firstCamera, chaseCamera, flyCamera]) {
      camera.aspect = window.innerWidth / window.innerHeight;
      camera.updateProjectionMatrix();
    }
    if (mapOpen) drawFullMap();
  }

  function animate(now) {
    requestAnimationFrame(animate);
    const dt = Math.min((now - lastTime) / 1000, 0.05);
    lastTime = now;
    if (messageTimer > 0) messageTimer = Math.max(0, messageTimer - dt);
    if (!mapOpen) {
      if (flyMode) updateFly(dt);
      else updateCar(dt);
      updateLandmarks();
      uiTimer += dt;
      if (uiTimer >= 0.1) {
        uiTimer = 0;
        updateHUD();
        drawMinimap();
      }
    }
    renderer.render(scene, activeCamera);
  }

  function init() {
    if (!cityData || !terrainData || !buildingsData) {
      loading.textContent = 'Missing map data';
      return;
    }
    buildTerrain();
    buildRoads();
    buildBuildings();
    buildCar();
    computeSpawn();
    setupMapData();
    setupLandmarks();
    loading.style.display = 'none';
    updateHUD();
    drawMinimap();
    window.addEventListener('resize', onResize);
    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('keyup', onKeyUp);
    document.addEventListener('mousemove', onMouseMove);
    requestAnimationFrame(animate);
  }

  window.TEANO_DEBUG = {
    state: () => ({
      speed,
      heading,
      firstPerson,
      flyMode,
      mapOpen,
      car: car.position.toArray(),
      fly: flyCamera.position.toArray(),
      landmarks: landmarks.length,
      currentLandmark,
      buildings: buildingBounds.length,
      mapReady
    })
  };

  setTimeout(init, 50);
})();
