(() => {
  const cityData = window.TEANO_CITY;
  const terrainData = window.TEANO_TERRAIN;
  const buildingsData = window.TEANO_BUILDINGS;
  const app = document.getElementById('app');
  const loading = document.getElementById('loading');
  const speedElement = document.getElementById('speed');
  const modeElement = document.getElementById('mode');
  const timeElement = document.getElementById('time');
  const objectiveElement = document.getElementById('objective');
  const messageElement = document.getElementById('message');
  const mapOverlay = document.getElementById('map-overlay');
  const mapCanvas = document.getElementById('map-canvas');
  const minimap = document.getElementById('minimap');
  const inventoryElement = document.getElementById('inventory');
  const grenadeAmmoElement = document.getElementById('grenade-ammo');
  const crosshairElement = document.getElementById('crosshair');
  const isTouchDevice = 'ontouchstart' in window || navigator.maxTouchPoints > 0;

  const renderer = new THREE.WebGLRenderer({ antialias: true });
  renderer.setSize(window.innerWidth, window.innerHeight);
  renderer.setPixelRatio(Math.min(window.devicePixelRatio || 1, isTouchDevice ? 1.5 : 2));
  renderer.shadowMap.enabled = true;
  renderer.shadowMap.type = THREE.PCFSoftShadowMap;
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.1;
  app.appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  scene.background = new THREE.Color(0x9fc5e8);
  scene.fog = new THREE.Fog(0xa8c8e8, 600, 3500);

  const firstCamera = new THREE.PerspectiveCamera(75, window.innerWidth / window.innerHeight, 0.05, 5000);
  const chaseCamera = new THREE.PerspectiveCamera(60, window.innerWidth / window.innerHeight, 0.1, 5000);
  const flyCamera = new THREE.PerspectiveCamera(75, window.innerWidth / window.innerHeight, 0.05, 5000);
  scene.add(flyCamera);
  let activeCamera = firstCamera;

  const hemisphere = new THREE.HemisphereLight(0xbbddff, 0x445566, 0.55);
  scene.add(hemisphere);
  const sun = new THREE.DirectionalLight(0xfff4e0, 1.6);
  sun.position.set(-500, 1000, 500);
  sun.castShadow = true;
  const shadowMapSize = isTouchDevice ? 1024 : 2048;
  sun.shadow.mapSize.width = shadowMapSize;
  sun.shadow.mapSize.height = shadowMapSize;
  sun.shadow.camera.near = 0.5;
  sun.shadow.camera.far = 3000;
  sun.shadow.camera.left = -600;
  sun.shadow.camera.right = 600;
  sun.shadow.camera.top = 600;
  sun.shadow.camera.bottom = -600;
  sun.shadow.bias = -0.0005;
  scene.add(sun);
  scene.add(sun.target);

  function addSky() {
    const skyGeo = new THREE.SphereGeometry(4500, 32, 15);
    const skyMat = new THREE.ShaderMaterial({
      uniforms: {
        topColor: { value: new THREE.Color(0x2a4a8a) },
        bottomColor: { value: new THREE.Color(0xcfe8ff) },
        offset: { value: 120 },
        exponent: { value: 0.7 }
      },
      vertexShader: `
        varying vec3 vWorldPosition;
        void main() {
          vec4 worldPosition = modelMatrix * vec4(position, 1.0);
          vWorldPosition = worldPosition.xyz;
          gl_Position = projectionMatrix * modelViewMatrix * vec4(position, 1.0);
        }
      `,
      fragmentShader: `
        uniform vec3 topColor;
        uniform vec3 bottomColor;
        uniform float offset;
        uniform float exponent;
        varying vec3 vWorldPosition;
        void main() {
          float h = normalize(vWorldPosition + vec3(0.0, offset, 0.0)).y;
          gl_FragColor = vec4(mix(bottomColor, topColor, max(pow(max(h, 0.0), exponent), 0.0)), 1.0);
        }
      `,
      side: THREE.BackSide,
      depthWrite: false,
      fog: false
    });
    const sky = new THREE.Mesh(skyGeo, skyMat);
    scene.add(sky);
    return skyMat;
  }
  const skyMaterial = addSky();

  const car = new THREE.Group();
  scene.add(car);
  let headlightBeam = null;
  const keys = {};
  const buildingBounds = [];
  const buildingCollisionGrid = new Map();
  const BUILDING_CELL_SIZE = 32;
  const debris = [];
  const debrisGeometry = new THREE.BoxGeometry(0.45, 0.45, 0.45);
  const debrisMaterials = [0xd9c7a3, 0xc9b18a, 0xb56a4a, 0x9e5944].map(color => new THREE.MeshLambertMaterial({ color }));
  const grenades = [];
  const explosions = [];
  const grenadeGeometry = new THREE.SphereGeometry(0.18, 8, 6);
  const grenadeMaterial = new THREE.MeshLambertMaterial({ color: 0x222222 });
  const explosionGeometry = new THREE.SphereGeometry(1, 12, 8);
  const MAX_GRENADE_AMMO = 6;
  const GRENADE_SPEED = 24;
  const GRENADE_FUSE = 3;
  const GRENADE_BLAST_RADIUS = 12;
  let grenadeAmmo = MAX_GRENADE_AMMO;
  let inventoryOpen = true;
  const trajectoryGeometry = new THREE.BufferGeometry();
  const trajectoryPositions = new Float32Array(24 * 3);
  trajectoryGeometry.setAttribute('position', new THREE.BufferAttribute(trajectoryPositions, 3));
  trajectoryGeometry.setDrawRange(0, 0);
  const trajectoryLine = new THREE.Line(trajectoryGeometry, new THREE.LineBasicMaterial({ color: 0xffd166, transparent: true, opacity: 0.65 }));
  trajectoryLine.frustumCulled = false;
  trajectoryLine.visible = false;
  scene.add(trajectoryLine);
  const mapRoads = [];
  const mapBuildings = [];
  const mapBounds = { minX: 0, maxX: 0, minZ: 0, maxZ: 0 };
  let mapReady = false;
  let speed = 0;
  let heading = 0;
  let steerSmoothed = 0;
  let bounceVel = 0;
  let bounceOffset = 0;
  let crashCooldown = 0;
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
  let cullTimer = 1;
  let lastTime = performance.now();
  let timeOfDay = 12;
  const DAY_DURATION = 600;
  const dayNight = {
    topDay: new THREE.Color(0x2a4a8a),
    bottomDay: new THREE.Color(0xcfe8ff),
    topSunset: new THREE.Color(0x5a3a6a),
    bottomSunset: new THREE.Color(0xf2a65a),
    topNight: new THREE.Color(0x050914),
    bottomNight: new THREE.Color(0x182238),
    sunDay: new THREE.Color(0xfff4e0),
    sunSet: new THREE.Color(0xff9a4a),
    hemiDay: new THREE.Color(0xbbddff),
    hemiNight: new THREE.Color(0x26334d),
    groundDay: new THREE.Color(0x445566),
    groundNight: new THREE.Color(0x11151f),
    direction: new THREE.Vector3(),
    top: new THREE.Color(),
    bottom: new THREE.Color()
  };

  const touchState = { throttle: false, brake: false, left: false, right: false, handbrake: false };

  let audioCtx = null;
  let engineOsc = null;
  let engineGain = null;
  let engineFilter = null;
  let audioReady = false;

  function initAudio() {
    if (audioReady) return;
    try {
      audioCtx = new (window.AudioContext || window.webkitAudioContext)();
      engineOsc = audioCtx.createOscillator();
      engineOsc.type = 'sawtooth';
      engineOsc.frequency.value = 60;
      engineFilter = audioCtx.createBiquadFilter();
      engineFilter.type = 'lowpass';
      engineFilter.frequency.value = 400;
      engineFilter.Q.value = 2;
      engineGain = audioCtx.createGain();
      engineGain.gain.value = 0;
      engineOsc.connect(engineFilter);
      engineFilter.connect(engineGain);
      engineGain.connect(audioCtx.destination);
      engineOsc.start();
      audioReady = true;
    } catch (e) { /* audio not available */ }
  }

  function updateEngineSound(speedRatio, throttle) {
    if (!audioReady || !audioCtx) return;
    const now = audioCtx.currentTime;
    const targetFreq = 55 + speedRatio * 180 + (throttle ? 20 : 0);
    const targetGain = 0.04 + speedRatio * 0.08 + (throttle ? 0.03 : 0);
    const targetFilter = 300 + speedRatio * 1200;
    engineOsc.frequency.setTargetAtTime(targetFreq, now, 0.08);
    engineGain.gain.setTargetAtTime(targetGain, now, 0.1);
    engineFilter.frequency.setTargetAtTime(targetFilter, now, 0.1);
  }

  function playCrashSound(intensity) {
    if (!audioReady || !audioCtx) return;
    const now = audioCtx.currentTime;
    const bufferSize = Math.floor(audioCtx.sampleRate * 0.25);
    const buffer = audioCtx.createBuffer(1, bufferSize, audioCtx.sampleRate);
    const data = buffer.getChannelData(0);
    for (let i = 0; i < bufferSize; i++) {
      data[i] = (Math.random() * 2 - 1) * Math.pow(1 - i / bufferSize, 2);
    }
    const noise = audioCtx.createBufferSource();
    noise.buffer = buffer;
    const gain = audioCtx.createGain();
    gain.gain.value = intensity * 0.4;
    const filter = audioCtx.createBiquadFilter();
    filter.type = 'lowpass';
    filter.frequency.value = 800;
    noise.connect(filter);
    filter.connect(gain);
    gain.connect(audioCtx.destination);
    noise.start(now);
  }

  function updateDayNight(dt, focus) {
    timeOfDay = (timeOfDay + dt * 24 / DAY_DURATION) % 24;
    const angle = (timeOfDay - 6) / 24 * Math.PI * 2;
    const sunHeight = Math.sin(angle);
    const daylight = clamp((sunHeight + 0.12) / 0.35, 0, 1);
    const twilight = clamp(1 - Math.abs(sunHeight) / 0.22, 0, 1);

    dayNight.direction.set(Math.cos(angle), sunHeight, 0.35).normalize();
    sun.target.position.copy(focus);
    sun.position.copy(focus).addScaledVector(dayNight.direction, 1000);
    sun.visible = daylight > 0.02;
    sun.intensity = daylight * 1.6;
    sun.color.copy(dayNight.sunDay).lerp(dayNight.sunSet, twilight);

    hemisphere.intensity = lerp(0.18, 0.55, daylight);
    hemisphere.color.copy(dayNight.hemiNight).lerp(dayNight.hemiDay, daylight);
    hemisphere.groundColor.copy(dayNight.groundNight).lerp(dayNight.groundDay, daylight);

    dayNight.top.copy(dayNight.topNight).lerp(dayNight.topDay, daylight).lerp(dayNight.topSunset, twilight * 0.55);
    dayNight.bottom.copy(dayNight.bottomNight).lerp(dayNight.bottomDay, daylight).lerp(dayNight.bottomSunset, twilight * 0.75);
    skyMaterial.uniforms.topColor.value.copy(dayNight.top);
    skyMaterial.uniforms.bottomColor.value.copy(dayNight.bottom);
    scene.background.copy(dayNight.bottom);
    scene.fog.color.copy(dayNight.bottom);
    renderer.toneMappingExposure = lerp(0.85, 1.1, daylight);

    if (headlightBeam) headlightBeam.intensity = (1 - daylight) * 2.4;
  }

  function formatTime(hour) {
    const whole = Math.floor(hour) % 24;
    const minutes = Math.floor((hour - Math.floor(hour)) * 60);
    return `${String(whole).padStart(2, '0')}:${String(minutes).padStart(2, '0')}`;
  }

  function advanceTime(hours) {
    timeOfDay = (timeOfDay + hours + 24) % 24;
    updateDayNight(0, flyMode ? flyCamera.position : car.position);
    updateHUD();
  }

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
    mesh.receiveShadow = true;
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
    if (['footway', 'cycleway', 'path', 'bridleway', 'steps'].includes(type)) return 2;
    if (type === 'pedestrian') return 4;
    if (type === 'service' || type === 'track') return 4;
    return 5;
  }

  function roadSurface(surface) {
    if (['cobblestone', 'sett', 'paving_stones'].includes(surface)) return 'cobblestone';
    if (['dirt', 'ground', 'mud', 'sand', 'grass', 'unpaved'].includes(surface)) return 'dirt';
    if (['gravel', 'pebblestone', 'fine_gravel', 'compacted'].includes(surface)) return 'gravel';
    if (['concrete', 'concrete:lanes', 'concrete:plates'].includes(surface)) return 'concrete';
    return 'asphalt';
  }

  function roadColor(type, surface) {
    if (surface === 'cobblestone') return new THREE.Color(0x8a8a8a);
    if (surface === 'dirt') return new THREE.Color(0x9a7a55);
    if (surface === 'gravel') return new THREE.Color(0x9a9a8a);
    if (surface === 'concrete') return new THREE.Color(0x808080);
    if (['motorway', 'trunk', 'primary'].includes(type)) return new THREE.Color(0x3b3b3b);
    if (['secondary', 'tertiary', 'tertiary_link'].includes(type)) return new THREE.Color(0x484848);
    return new THREE.Color(0x565656);
  }

  function addRoadQuad(positions, colors, uvs, indices, a, b, width, yOffset, color) {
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
    const uLength = length / 4;
    uvs.push(0, 0, 0, 1, uLength, 0, uLength, 1);
    indices.push(base, base + 1, base + 2, base + 1, base + 3, base + 2);
  }

  function buildRoads() {
    const groups = {};
    for (const surface of ['asphalt', 'cobblestone', 'dirt', 'gravel', 'concrete']) {
      groups[surface] = { positions: [], colors: [], uvs: [], indices: [] };
    }
    const shoulderColor = new THREE.Color(0x8d8d8d);
    for (const road of cityData.roads) {
      const surface = roadSurface(road.surface);
      const group = groups[surface];
      const shoulderGroup = groups.asphalt;
      const width = roadWidth(road.type);
      const color = roadColor(road.type, surface);
      for (let i = 0; i < road.points.length - 1; i++) {
        const a = road.points[i];
        const b = road.points[i + 1];
        addRoadQuad(shoulderGroup.positions, shoulderGroup.colors, shoulderGroup.uvs, shoulderGroup.indices, a, b, width + 2, 0.02, shoulderColor);
        addRoadQuad(group.positions, group.colors, group.uvs, group.indices, a, b, width, 0.05, color);
      }
    }
    for (const [surface, group] of Object.entries(groups)) {
      if (!group.positions.length) continue;
      const geometry = new THREE.BufferGeometry();
      geometry.setAttribute('position', new THREE.Float32BufferAttribute(group.positions, 3));
      geometry.setAttribute('color', new THREE.Float32BufferAttribute(group.colors, 3));
      geometry.setAttribute('uv', new THREE.Float32BufferAttribute(group.uvs, 2));
      geometry.setIndex(group.indices);
      geometry.computeVertexNormals();
      const material = new THREE.MeshLambertMaterial({ vertexColors: true, map: createRoadTexture(surface), side: THREE.DoubleSide });
      addStaticMesh(geometry, material);
    }
  }

  function createRoadTexture(surface) {
    const canvas = document.createElement('canvas');
    canvas.width = 128;
    canvas.height = 128;
    const ctx = canvas.getContext('2d');
    const bases = { asphalt: '#c8c8c8', cobblestone: '#d0c8c0', dirt: '#d8c8b0', gravel: '#d0d0c8', concrete: '#d8d8d8' };
    ctx.fillStyle = bases[surface] || bases.asphalt;
    ctx.fillRect(0, 0, 128, 128);
    if (surface === 'cobblestone') {
      for (let row = 0; row < 8; row++) {
        const y = row * 16;
        for (let col = -1; col < 9; col++) {
          const x = col * 16 + (row % 2) * 8;
          const shade = 170 + ((row * 7 + col * 13 + 35) % 45);
          ctx.fillStyle = `rgb(${shade},${shade - 5},${shade - 10})`;
          ctx.fillRect(x + 1, y + 1, 14, 14);
          ctx.strokeStyle = 'rgba(60,55,50,0.35)';
          ctx.lineWidth = 1;
          ctx.strokeRect(x, y, 16, 16);
        }
      }
    } else {
      const count = surface === 'dirt' ? 1200 : 800;
      for (let i = 0; i < count; i++) {
        const x = (i * 73 + surface.length * 31) % 128;
        const y = (i * 151 + surface.length * 17) % 128;
        const shade = 150 + ((i * 37 + surface.length * 11) % 90);
        const alpha = surface === 'dirt' ? 0.35 : 0.22;
        ctx.fillStyle = `rgba(${shade},${shade - 5},${shade - 10},${alpha})`;
        const size = surface === 'gravel' ? 2 : (i % 3 === 0 ? 2 : 1);
        ctx.fillRect(x, y, size, size);
      }
      if (surface === 'concrete') {
        ctx.strokeStyle = 'rgba(80,80,80,0.18)';
        ctx.lineWidth = 1;
        for (let i = 0; i < 128; i += 32) {
          ctx.beginPath();
          ctx.moveTo(0, i);
          ctx.lineTo(128, i);
          ctx.stroke();
          ctx.beginPath();
          ctx.moveTo(i, 0);
          ctx.lineTo(i, 128);
          ctx.stroke();
        }
      }
    }
    const texture = new THREE.CanvasTexture(canvas);
    texture.wrapS = THREE.RepeatWrapping;
    texture.wrapT = THREE.RepeatWrapping;
    texture.anisotropy = 8;
    return texture;
  }

  function createFacadeTexture(variant) {
    const styles = [
      { base: '#f0eadc', shutter: '#61745a', frame: '#f8f5ee', cols: 2, rows: 2, balcony: false, stone: false },
      { base: '#e9e2d4', shutter: '#7a5b45', frame: '#fffaf0', cols: 3, rows: 2, balcony: true, stone: true },
      { base: '#f3eee4', shutter: '#4f6f73', frame: '#f4f0e6', cols: 2, rows: 3, balcony: false, stone: false },
      { base: '#e6ddcf', shutter: '#6b5540', frame: '#f7f1e5', cols: 3, rows: 3, balcony: false, stone: true },
      { base: '#f1e7d8', shutter: '#556b4f', frame: '#fff8ec', cols: 2, rows: 2, balcony: true, stone: false },
      { base: '#ece4d8', shutter: '#765044', frame: '#f8f2e8', cols: 3, rows: 2, balcony: false, stone: false }
    ];
    const style = styles[variant % styles.length];
    const canvas = document.createElement('canvas');
    canvas.width = 512;
    canvas.height = 512;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = style.base;
    ctx.fillRect(0, 0, 512, 512);
    for (let i = 0; i < 1800; i++) {
      const x = (i * 73 + variant * 41) % 512;
      const y = (i * 151 + variant * 67) % 512;
      const shade = 190 + ((i + variant * 19) % 45);
      ctx.fillStyle = `rgba(${shade},${shade - 4},${shade - 10},0.10)`;
      ctx.fillRect(x, y, 3, 3);
    }
    ctx.fillStyle = 'rgba(90,75,60,0.12)';
    for (let row = 1; row < style.rows; row++) {
      ctx.fillRect(0, row * 512 / style.rows, 512, 3);
    }
    if (style.stone) {
      ctx.fillStyle = 'rgba(110,100,88,0.22)';
      ctx.fillRect(0, 472, 512, 40);
      ctx.strokeStyle = 'rgba(80,70,60,0.25)';
      ctx.lineWidth = 2;
      for (let x = 0; x < 512; x += 64) {
        ctx.beginPath();
        ctx.moveTo(x, 472);
        ctx.lineTo(x, 512);
        ctx.stroke();
      }
      ctx.beginPath();
      ctx.moveTo(0, 492);
      ctx.lineTo(512, 492);
      ctx.stroke();
    }
    const cellW = 512 / style.cols;
    const cellH = 512 / style.rows;
    const windowW = style.cols === 3 ? 54 : 72;
    const windowH = style.rows === 3 ? 82 : 112;
    for (let row = 0; row < style.rows; row++) {
      for (let col = 0; col < style.cols; col++) {
        const x = col * cellW + (cellW - windowW) / 2;
        const y = row * cellH + (cellH - windowH) / 2 - 8;
        ctx.fillStyle = 'rgba(70,60,50,0.18)';
        ctx.fillRect(x - 12, y - 14, windowW + 24, 10);
        ctx.fillStyle = style.frame;
        ctx.fillRect(x - 8, y - 8, windowW + 16, windowH + 16);
        const shutterW = Math.max(12, windowW * 0.26);
        ctx.fillStyle = style.shutter;
        ctx.fillRect(x - 8 - shutterW, y, shutterW, windowH);
        ctx.fillRect(x + windowW + 8, y, shutterW, windowH);
        ctx.fillStyle = 'rgba(0,0,0,0.18)';
        for (let sy = y + 8; sy < y + windowH; sy += 12) {
          ctx.fillRect(x - 8 - shutterW, sy, shutterW, 2);
          ctx.fillRect(x + windowW + 8, sy, shutterW, 2);
        }
        const glass = ctx.createLinearGradient(x, y, x + windowW, y + windowH);
        glass.addColorStop(0, '#8295a3');
        glass.addColorStop(0.45, '#405868');
        glass.addColorStop(1, '#172b3d');
        ctx.fillStyle = glass;
        ctx.fillRect(x, y, windowW, windowH);
        ctx.fillStyle = style.frame;
        ctx.fillRect(x + windowW / 2 - 3, y, 6, windowH);
        ctx.fillRect(x, y + windowH / 2 - 3, windowW, 6);
        ctx.fillStyle = '#cfc4b2';
        ctx.fillRect(x - 12, y + windowH + 8, windowW + 24, 10);
        ctx.fillStyle = 'rgba(60,50,40,0.25)';
        ctx.fillRect(x - 12, y + windowH + 18, windowW + 24, 4);
        if (style.balcony) {
          const railY = y + windowH + 24;
          ctx.strokeStyle = '#3d3a36';
          ctx.lineWidth = 4;
          ctx.beginPath();
          ctx.moveTo(x - 18, railY);
          ctx.lineTo(x + windowW + 18, railY);
          ctx.stroke();
          ctx.lineWidth = 2;
          for (let rx = x - 14; rx <= x + windowW + 14; rx += 14) {
            ctx.beginPath();
            ctx.moveTo(rx, railY);
            ctx.lineTo(rx, railY + 28);
            ctx.stroke();
          }
          ctx.beginPath();
          ctx.moveTo(x - 18, railY + 28);
          ctx.lineTo(x + windowW + 18, railY + 28);
          ctx.stroke();
        }
      }
    }
    const texture = new THREE.CanvasTexture(canvas);
    texture.wrapS = THREE.RepeatWrapping;
    texture.wrapT = THREE.RepeatWrapping;
    texture.repeat.set(0.125, 0.125);
    texture.anisotropy = 8;
    return texture;
  }

  function createRoofTexture(variant) {
    const styles = [
      { size: 32, shade: 218 },
      { size: 40, shade: 205 },
      { size: 28, shade: 228 },
      { size: 36, shade: 198 }
    ];
    const style = styles[variant % styles.length];
    const canvas = document.createElement('canvas');
    canvas.width = 256;
    canvas.height = 256;
    const ctx = canvas.getContext('2d');
    ctx.fillStyle = '#c9b8a8';
    ctx.fillRect(0, 0, 256, 256);
    const rows = Math.ceil(256 / style.size) + 1;
    const cols = Math.ceil(256 / style.size) + 2;
    for (let row = -1; row < rows; row++) {
      const y = row * style.size;
      for (let col = -1; col < cols; col++) {
        const x = col * style.size + (row % 2) * style.size / 2;
        const shade = style.shade + ((row * 7 + col * 13 + variant * 17) % 31) - 15;
        ctx.fillStyle = `rgb(${shade},${shade - 8},${shade - 14})`;
        ctx.beginPath();
        ctx.moveTo(x + 1, y + style.size);
        ctx.lineTo(x + 1, y + style.size * 0.35);
        ctx.quadraticCurveTo(x + style.size / 2, y - 4, x + style.size - 1, y + style.size * 0.35);
        ctx.lineTo(x + style.size - 1, y + style.size);
        ctx.closePath();
        ctx.fill();
        ctx.strokeStyle = 'rgba(70,45,35,0.35)';
        ctx.lineWidth = 2;
        ctx.stroke();
        ctx.fillStyle = 'rgba(255,255,255,0.16)';
        ctx.fillRect(x + 4, y + style.size * 0.35, style.size - 8, 3);
      }
    }
    for (let i = 0; i < 180; i++) {
      const x = (i * 37 + variant * 29) % 256;
      const y = (i * 83 + variant * 47) % 256;
      ctx.fillStyle = 'rgba(70,85,55,0.08)';
      ctx.fillRect(x, y, 4, 4);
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
    const FACADE_VARIANTS = 6;
    const ROOF_VARIANTS = 4;
    const wallPalette = [0xd9c7a3, 0xc9b18a, 0xe0d2b4, 0xbfa58a];
    const roofPalette = [0xb56a4a, 0x9e5944, 0xc07a56, 0x8f4f3f];
    const wallMaterials = Array.from({ length: FACADE_VARIANTS }, (_, style) => new THREE.MeshLambertMaterial({
      vertexColors: true,
      map: createFacadeTexture(style),
      side: THREE.DoubleSide
    }));
    const roofMaterials = Array.from({ length: ROOF_VARIANTS }, (_, style) => new THREE.MeshLambertMaterial({
      vertexColors: true,
      map: createRoofTexture(style),
      side: THREE.DoubleSide
    }));
    buildingsData.forEach((building, index) => {
      const points = building.points;
      if (points.length < 4) return;
      const facadeStyle = (index * 17 + 3) % FACADE_VARIANTS;
      const roofStyle = (index * 11 + 5) % ROOF_VARIANTS;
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
      const group = new THREE.Group();
      group.matrixAutoUpdate = false;
      if (walls) {
        const mesh = new THREE.Mesh(walls, wallMaterials[facadeStyle]);
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        mesh.matrixAutoUpdate = false;
        mesh.updateMatrix();
        group.add(mesh);
      }
      if (roofs) {
        const mesh = new THREE.Mesh(roofs, roofMaterials[roofStyle]);
        mesh.castShadow = true;
        mesh.receiveShadow = true;
        mesh.matrixAutoUpdate = false;
        mesh.updateMatrix();
        group.add(mesh);
      }
      group.updateMatrix();
      scene.add(group);
      buildingBounds.push({
        minX,
        maxX,
        minZ,
        maxZ,
        centerX: (minX + maxX) / 2,
        centerZ: (minZ + maxZ) / 2,
        radius: Math.max(1, Math.hypot(maxX - minX, maxZ - minZ) / 2),
        destroyed: false,
        group
      });
    });
  }

  function buildCar() {
    const bodyMaterial = new THREE.MeshStandardMaterial({ color: 0xc0392b, roughness: 0.7, metalness: 0.15 });
    const darkMaterial = new THREE.MeshStandardMaterial({ color: 0x20242c, roughness: 0.7 });
    const wheelMaterial = new THREE.MeshStandardMaterial({ color: 0x151515, roughness: 0.9 });
    const rimMaterial = new THREE.MeshStandardMaterial({ color: 0xa0a0a0, roughness: 0.5, metalness: 0.4 });
    function box(width, height, depth, x, y, z, material) {
      const mesh = new THREE.Mesh(new THREE.BoxGeometry(width, height, depth), material);
      mesh.position.set(x, y, z);
      mesh.castShadow = true;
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
        wheel.castShadow = true;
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
    headlightBeam = new THREE.SpotLight(0xfff1c0, 0, 120, Math.PI / 5, 0.45, 1);
    headlightBeam.position.set(0, 0.8, -2);
    headlightBeam.target.position.set(0, 0.2, -25);
    car.add(headlightBeam);
    car.add(headlightBeam.target);
    car.add(firstCamera);
    firstCamera.position.set(0, 1.65, -1.1);
    car.add(chaseCamera);
    chaseCamera.position.set(0, 4, 8);
    chaseCamera.rotation.x = -0.25;
  }

  function buildBuildingCollisionIndex() {
    buildingCollisionGrid.clear();
    for (const bounds of buildingBounds) {
      const minCellX = Math.floor(bounds.minX / BUILDING_CELL_SIZE);
      const maxCellX = Math.floor(bounds.maxX / BUILDING_CELL_SIZE);
      const minCellZ = Math.floor(bounds.minZ / BUILDING_CELL_SIZE);
      const maxCellZ = Math.floor(bounds.maxZ / BUILDING_CELL_SIZE);
      for (let cellX = minCellX; cellX <= maxCellX; cellX++) {
        for (let cellZ = minCellZ; cellZ <= maxCellZ; cellZ++) {
          const key = `${cellX},${cellZ}`;
          if (!buildingCollisionGrid.has(key)) buildingCollisionGrid.set(key, []);
          buildingCollisionGrid.get(key).push(bounds);
        }
      }
    }
  }

  function collides(x, z, radius = 1.2) {
    const minCellX = Math.floor((x - radius) / BUILDING_CELL_SIZE);
    const maxCellX = Math.floor((x + radius) / BUILDING_CELL_SIZE);
    const minCellZ = Math.floor((z - radius) / BUILDING_CELL_SIZE);
    const maxCellZ = Math.floor((z + radius) / BUILDING_CELL_SIZE);
    const seen = new Set();
    for (let cellX = minCellX; cellX <= maxCellX; cellX++) {
      for (let cellZ = minCellZ; cellZ <= maxCellZ; cellZ++) {
        const candidates = buildingCollisionGrid.get(`${cellX},${cellZ}`);
        if (!candidates) continue;
        for (const bounds of candidates) {
          if (seen.has(bounds)) continue;
          seen.add(bounds);
          if (bounds.destroyed) continue;
          if (x > bounds.minX - radius && x < bounds.maxX + radius && z > bounds.minZ - radius && z < bounds.maxZ + radius) return bounds;
        }
      }
    }
    return null;
  }

  function spawnDebris(bounds, impact) {
    const count = Math.min(24, Math.max(8, Math.floor(impact)));
    const base = sampleHeight(bounds.centerX, bounds.centerZ);
    for (let i = 0; i < count; i++) {
      if (debris.length >= 120) {
        const old = debris.shift();
        scene.remove(old.mesh);
      }
      const mesh = new THREE.Mesh(debrisGeometry, debrisMaterials[i % debrisMaterials.length]);
      const angle = Math.random() * Math.PI * 2;
      const radius = bounds.radius * Math.random();
      mesh.position.set(bounds.centerX + Math.cos(angle) * radius, base + 1 + Math.random() * 2, bounds.centerZ + Math.sin(angle) * radius);
      mesh.scale.setScalar(0.6 + Math.random() * 0.8);
      scene.add(mesh);
      const speed = 2 + Math.random() * 4;
      debris.push({
        mesh,
        velocity: new THREE.Vector3(Math.cos(angle) * speed, 3 + Math.random() * 4, Math.sin(angle) * speed),
        spin: new THREE.Vector3((Math.random() - 0.5) * 8, (Math.random() - 0.5) * 8, (Math.random() - 0.5) * 8),
        life: 2 + Math.random()
      });
    }
  }

  function destroyBuilding(bounds, impact) {
    if (bounds.destroyed) return;
    bounds.destroyed = true;
    if (bounds.group) bounds.group.visible = false;
    spawnDebris(bounds, impact);
  }

  function updateDebris(dt) {
    for (let i = debris.length - 1; i >= 0; i--) {
      const item = debris[i];
      item.life -= dt;
      if (item.life <= 0) {
        scene.remove(item.mesh);
        debris.splice(i, 1);
        continue;
      }
      item.velocity.y -= 9.8 * dt;
      item.mesh.position.addScaledVector(item.velocity, dt);
      item.mesh.rotation.x += item.spin.x * dt;
      item.mesh.rotation.y += item.spin.y * dt;
      item.mesh.rotation.z += item.spin.z * dt;
      const ground = sampleHeight(item.mesh.position.x, item.mesh.position.z) + 0.2;
      if (item.mesh.position.y < ground) {
        item.mesh.position.y = ground;
        item.velocity.y *= -0.25;
        item.velocity.x *= 0.7;
        item.velocity.z *= 0.7;
      }
    }
  }

  function updateBuildingVisibility(focus) {
    const cullDistance = isTouchDevice ? 350 : 600;
    const shadowDistance = isTouchDevice ? 140 : 220;
    for (const bounds of buildingBounds) {
      if (!bounds.group) continue;
      const dx = bounds.centerX - focus.x;
      const dz = bounds.centerZ - focus.z;
      const distanceSq = dx * dx + dz * dz;
      const range = cullDistance + bounds.radius;
      const visible = !bounds.destroyed && distanceSq < range * range;
      bounds.group.visible = visible;
      const castShadow = visible && distanceSq < shadowDistance * shadowDistance;
      for (const child of bounds.group.children) child.castShadow = castShadow;
    }
  }

  function getAimDirection() {
    const camera = flyMode ? flyCamera : firstCamera;
    return camera.getWorldDirection(new THREE.Vector3()).normalize();
  }

  function getGrenadeStart(direction) {
    const start = flyMode ? flyCamera.position.clone() : car.position.clone().add(new THREE.Vector3(0, 1.5, 0));
    return start.addScaledVector(direction, 2);
  }

  function getGrenadeVelocity(direction) {
    const velocity = direction.clone().multiplyScalar(GRENADE_SPEED);
    velocity.y += flyMode ? 2 : 5;
    return velocity;
  }

  function updateTrajectory() {
    const aiming = inventoryOpen && !mapOpen && (firstPerson || flyMode);
    if (crosshairElement) crosshairElement.classList.toggle('hidden', !aiming);
    trajectoryLine.visible = aiming && grenadeAmmo > 0;
    if (!trajectoryLine.visible) return;
    const direction = getAimDirection();
    const point = getGrenadeStart(direction);
    const velocity = getGrenadeVelocity(direction);
    const step = 0.12;
    let count = 0;
    for (let i = 0; i < 24; i++) {
      trajectoryPositions[i * 3] = point.x;
      trajectoryPositions[i * 3 + 1] = point.y;
      trajectoryPositions[i * 3 + 2] = point.z;
      count++;
      velocity.y -= 9.8 * step;
      point.addScaledVector(velocity, step);
      if (point.y <= sampleHeight(point.x, point.z) + 0.18) break;
    }
    trajectoryGeometry.setDrawRange(0, count);
    trajectoryGeometry.attributes.position.needsUpdate = true;
  }

  function throwGrenade() {
    if (mapOpen) return;
    if (grenadeAmmo <= 0) {
      message = 'OUT OF GRENADES';
      messageTimer = 2;
      updateHUD();
      return;
    }
    grenadeAmmo--;
    const direction = getAimDirection();
    const mesh = new THREE.Mesh(grenadeGeometry, grenadeMaterial);
    mesh.position.copy(getGrenadeStart(direction));
    scene.add(mesh);
    grenades.push({ mesh, velocity: getGrenadeVelocity(direction), fuse: GRENADE_FUSE });
    updateHUD();
  }

  function explodeGrenade(grenade) {
    const index = grenades.indexOf(grenade);
    if (index >= 0) grenades.splice(index, 1);
    const position = grenade.mesh.position.clone();
    scene.remove(grenade.mesh);
    const radius = GRENADE_BLAST_RADIUS;
    let destroyedCount = 0;
    for (const bounds of buildingBounds) {
      if (bounds.destroyed) continue;
      const dx = bounds.centerX - position.x;
      const dz = bounds.centerZ - position.z;
      const range = radius + bounds.radius;
      if (dx * dx + dz * dz <= range * range) {
        destroyBuilding(bounds, 20);
        destroyedCount++;
      }
    }
    spawnDebris({ centerX: position.x, centerZ: position.z, radius: 4 }, 20);
    const material = new THREE.MeshBasicMaterial({ color: 0xffa040, transparent: true, opacity: 0.85 });
    const mesh = new THREE.Mesh(explosionGeometry, material);
    mesh.position.copy(position);
    scene.add(mesh);
    explosions.push({ mesh, life: 0.5, radius });
    message = destroyedCount ? `BOOM! ${destroyedCount} BUILDING${destroyedCount === 1 ? '' : 'S'} DESTROYED` : 'BOOM!';
    messageTimer = 1.5;
    updateHUD();
    playCrashSound(1);
  }

  function updateGrenades(dt) {
    for (let i = grenades.length - 1; i >= 0; i--) {
      const grenade = grenades[i];
      grenade.fuse -= dt;
      grenade.velocity.y -= 9.8 * dt;
      grenade.mesh.position.addScaledVector(grenade.velocity, dt);
      grenade.mesh.rotation.x += dt * 8;
      grenade.mesh.rotation.z += dt * 5;
      const ground = sampleHeight(grenade.mesh.position.x, grenade.mesh.position.z) + 0.18;
      const hit = collides(grenade.mesh.position.x, grenade.mesh.position.z, 0.3);
      if (hit || grenade.mesh.position.y <= ground || grenade.fuse <= 0) {
        explodeGrenade(grenade);
      }
    }
  }

  function updateExplosions(dt) {
    for (let i = explosions.length - 1; i >= 0; i--) {
      const explosion = explosions[i];
      explosion.life -= dt;
      if (explosion.life <= 0) {
        scene.remove(explosion.mesh);
        explosion.mesh.material.dispose();
        explosions.splice(i, 1);
        continue;
      }
      const progress = 1 - explosion.life / 0.5;
      explosion.mesh.scale.setScalar(1 + progress * explosion.radius);
      explosion.mesh.material.opacity = explosion.life / 0.5 * 0.85;
    }
  }

  function toggleInventory() {
    inventoryOpen = !inventoryOpen;
    updateHUD();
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
    const throttle = keys.KeyW || keys.ArrowUp || touchState.throttle ? 1 : 0;
    const brake = keys.KeyS || keys.ArrowDown || touchState.brake ? 1 : 0;
    let steerInput = 0;
    if (keys.KeyA || keys.ArrowLeft || touchState.left) steerInput -= 1;
    if (keys.KeyD || keys.ArrowRight || touchState.right) steerInput += 1;
    const handbrake = !!keys.Space || touchState.handbrake;

    steerSmoothed = moveToward(steerSmoothed, steerInput, 6 * dt);

    if (handbrake) {
      speed = moveToward(speed, 0, 22 * dt);
    } else if (throttle && !brake) {
      const speedRatio = clamp(speed / 33, 0, 1);
      speed += (9.5 * (1 - speedRatio * 0.7)) * dt;
    } else if (brake && !throttle) {
      if (speed > 0.5) {
        speed -= 16 * dt;
      } else {
        speed -= 6 * dt;
      }
    } else {
      const engineBrake = 1.2 + Math.abs(speed) * 0.08;
      speed = moveToward(speed, 0, engineBrake * dt);
    }
    speed = clamp(speed, -8, 33);

    if (Math.abs(speed) > 0.15 && Math.abs(steerSmoothed) > 0.01) {
      const direction = speed >= 0 ? 1 : -1;
      const speedFactor = clamp(Math.abs(speed) / 6, 0, 1) * (1 - clamp((Math.abs(speed) - 18) / 30, 0, 0.55));
      const turnRate = handbrake ? 2.4 : 1.5;
      heading -= steerSmoothed * dt * turnRate * speedFactor * direction;
    }
    car.rotation.y = heading;

    const forward = new THREE.Vector3(-Math.sin(heading), 0, -Math.cos(heading));
    const next = car.position.clone().addScaledVector(forward, speed * dt);
    next.y = sampleHeight(next.x, next.z);
    crashCooldown = Math.max(0, crashCooldown - dt);
    const hit = collides(next.x, next.z);
    if (!hit) {
      car.position.copy(next);
      bounceVel *= Math.max(0, 1 - 8 * dt);
      bounceOffset += bounceVel * dt;
      bounceOffset *= Math.max(0, 1 - 6 * dt);
    } else {
      const impact = Math.abs(speed);
      if (impact > 8) destroyBuilding(hit, impact);
      bounceVel = -Math.sign(speed || 1) * impact * 0.4;
      speed = 0;
      if (crashCooldown <= 0 && impact > 3) {
        playCrashSound(impact > 8 ? 1 : Math.min(impact / 20, 1));
        crashCooldown = 0.4;
      }
    }
    car.position.y = sampleHeight(car.position.x, car.position.z) + bounceOffset;

    const ratio = clamp(Math.abs(speed) / 33, 0, 1);
    firstCamera.fov = lerp(72, 82, ratio);
    chaseCamera.fov = lerp(58, 68, ratio);
    firstCamera.updateProjectionMatrix();
    chaseCamera.updateProjectionMatrix();

    updateEngineSound(Math.abs(speed) / 33, throttle);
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
    if (keys.KeyW || keys.ArrowUp || touchState.throttle) move.add(forward);
    if (keys.KeyS || keys.ArrowDown || touchState.brake) move.sub(forward);
    if (keys.KeyD || keys.ArrowRight || touchState.right) move.add(right);
    if (keys.KeyA || keys.ArrowLeft || touchState.left) move.sub(right);
    if (keys.Space || touchState.handbrake) move.y += 1;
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
    const special = /church|chapel|cathedral|station|hospital|town hall|castle|palace|municipal|chiesa|cattedrale|castello|basilica|santuario|ospedale|stazione|municipio|scuola|alberghiero|teatro|auditorium|carabinieri|luogo di culto/i;
    const named = buildingsData.filter(building => building.name || building.use);
    const chosen = named.filter(building => special.test(`${building.name || ''} ${building.use || ''}`)).sort((a, b) => Number(!!b.name) - Number(!!a.name)).slice(0, 5);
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
      name: building.name || building.use || `Landmark ${landmarks.length + 1}`,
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
      const previousAmmo = grenadeAmmo;
      grenadeAmmo = Math.min(MAX_GRENADE_AMMO, grenadeAmmo + 2);
      const resupply = grenadeAmmo - previousAmmo;
      const resupplyText = resupply ? `  +${resupply} GRENADES` : '';
      currentLandmark++;
      if (currentLandmark >= landmarks.length) {
        message = `TOUR COMPLETE!${resupplyText}`;
        messageTimer = 4;
        objectiveText = 'TOUR COMPLETE';
        objectiveDistance = 0;
      } else {
        message = `VISITED: ${landmark.name}${resupplyText}`;
        messageTimer = 2;
      }
    }
  }

  function updateHUD() {
    speedElement.textContent = `${Math.round(flyMode ? 0 : Math.abs(speed) * 3.6)} KM/H`;
    modeElement.textContent = flyMode ? 'FLY MODE' : (firstPerson ? 'FIRST PERSON' : 'CHASE CAMERA');
    timeElement.textContent = formatTime(timeOfDay);
    inventoryElement.classList.toggle('hidden', !inventoryOpen);
    grenadeAmmoElement.textContent = `×${grenadeAmmo}`;
    if (currentLandmark >= landmarks.length) {
      objectiveElement.textContent = 'TOUR COMPLETE!';
    } else {
      objectiveElement.textContent = `TOUR: ${objectiveText} - ${Math.round(objectiveDistance)} m`;
    }
    messageElement.textContent = messageTimer > 0 ? message : '';
  }

  function onKeyDown(event) {
    initAudio();
    if (audioCtx && audioCtx.state === 'suspended') audioCtx.resume();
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
    } else if (event.code === 'KeyT' && !mapOpen) {
      advanceTime(3);
    } else if (event.code === 'KeyG' && !mapOpen) {
      throwGrenade();
    } else if (event.code === 'KeyI') {
      toggleInventory();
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

  function onMouseDown(event) {
    if (event.button !== 0 || mapOpen || !flyMode || isTouchDevice) return;
    if (event.target.closest && event.target.closest('button')) return;
    initAudio();
    if (audioCtx && audioCtx.state === 'suspended') audioCtx.resume();
    throwGrenade();
  }

  function bindTouchButton(id, onDown, onUp) {
    const el = document.getElementById(id);
    if (!el) return;
    const down = (e) => { e.preventDefault(); initAudio(); if (audioCtx && audioCtx.state === 'suspended') audioCtx.resume(); onDown(); };
    const up = (e) => { e.preventDefault(); onUp(); };
    el.addEventListener('touchstart', down, { passive: false });
    el.addEventListener('touchend', up, { passive: false });
    el.addEventListener('touchcancel', up, { passive: false });
    el.addEventListener('mousedown', down);
    el.addEventListener('mouseup', up);
    el.addEventListener('mouseleave', up);
  }

  function setupTouchControls() {
    if (!isTouchDevice) return;
    document.body.classList.add('touch-device');
    bindTouchButton('btn-throttle', () => touchState.throttle = true, () => touchState.throttle = false);
    bindTouchButton('btn-brake', () => touchState.brake = true, () => touchState.brake = false);
    bindTouchButton('btn-left', () => touchState.left = true, () => touchState.left = false);
    bindTouchButton('btn-right', () => touchState.right = true, () => touchState.right = false);
    bindTouchButton('btn-handbrake', () => touchState.handbrake = true, () => touchState.handbrake = false);
    bindTouchButton('btn-fly', () => toggleFly(), () => {});
    bindTouchButton('btn-map', () => toggleMap(), () => {});
    bindTouchButton('btn-camera', () => toggleCamera(), () => {});
    bindTouchButton('btn-time', () => advanceTime(3), () => {});
    bindTouchButton('btn-grenade', () => throwGrenade(), () => {});
    bindTouchButton('btn-inventory', () => toggleInventory(), () => {});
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
    const focus = flyMode ? flyCamera.position : car.position;
    updateDebris(dt);
    updateGrenades(dt);
    updateExplosions(dt);
    updateTrajectory();
    cullTimer += dt;
    if (cullTimer >= 0.25) {
      cullTimer = 0;
      updateBuildingVisibility(focus);
    }
    updateDayNight(dt, focus);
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
    buildBuildingCollisionIndex();
    buildCar();
    computeSpawn();
    updateBuildingVisibility(car.position);
    setupMapData();
    setupLandmarks();
    setupTouchControls();
    updateDayNight(0, car.position);
    loading.style.display = 'none';
    updateHUD();
    drawMinimap();
    window.addEventListener('resize', onResize);
    window.addEventListener('keydown', onKeyDown);
    window.addEventListener('keyup', onKeyUp);
    document.addEventListener('mousemove', onMouseMove);
    document.addEventListener('mousedown', onMouseDown);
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
      mapReady,
      time: timeOfDay,
      destroyed: buildingBounds.filter(bounds => bounds.destroyed).length,
      debris: debris.length,
      grenadeAmmo,
      inventoryOpen,
      grenades: grenades.length,
      explosions: explosions.length,
      trajectoryVisible: trajectoryLine.visible,
      collisionCells: buildingCollisionGrid.size
    })
  };

  setTimeout(init, 50);
})();
