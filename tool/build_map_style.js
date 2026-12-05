// Generates assets/zamora-night.json: a detailed night style for Ztaxi.
// Usage: node tool/build_map_style.js assets/zamora-night.json
// Edit colours and layers here, never the generated JSON by hand.
const fs = require('fs');

const C = {
  land: '#1f252c',
  residential: '#232a32',
  commercial: '#272a33',
  industrial: '#25292e',
  education: '#2a2836',
  hospital: '#33262b',
  cemetery: '#1f2d27',
  wood: '#1b2c24',
  grass: '#1e3027',
  farmland: '#212a24',
  park: '#1d3a2b',
  parkEdge: '#285039',
  pitch: '#1f4230',
  water: '#123049',
  waterEdge: '#1d4566',
  waterway: '#1f5078',
  buildingShadow: '#11151a',
  building: '#38424e',
  buildingEdge: '#4a5664',
  casing: '#12161b',
  minor: '#414c59',
  service: '#323b46',
  tertiary: '#4a5563',
  secondary: '#57616f',
  primary: '#7a6c4f',
  path: '#566270',
  rail: '#4d5560',
  labelSoft: '#95a1ad',
  halo: '#151a20',
  waterLabel: '#6f9cc0',
  peak: '#a99d84',
};

const name = ['coalesce', ['get', 'name:es'], ['get', 'name:latin'], ['get', 'name']];
const zoom = (...stops) => ['interpolate', ['exponential', 1.5], ['zoom'], ...stops];
const classIs = (...classes) => ['match', ['get', 'class'], classes, true, false];
const notTunnel = ['!=', ['get', 'brunnel'], 'tunnel'];
const isBridge = ['==', ['get', 'brunnel'], 'bridge'];
const font = (weight) => [`Noto Sans ${weight}`];

// Road classes from minor to major, with widths (px) at zoom 12 / 15 / 18.
const roads = [
  { id: 'service', classes: ['service', 'track'], color: C.service, w: [0, 1, 6], min: 14 },
  { id: 'minor', classes: ['minor'], color: C.minor, w: [0.4, 2.5, 11], min: 12 },
  { id: 'tertiary', classes: ['tertiary'], color: C.tertiary, w: [0.8, 3.5, 13], min: 11 },
  { id: 'secondary', classes: ['secondary'], color: C.secondary, w: [1, 4, 15], min: 10 },
  { id: 'primary', classes: ['primary', 'trunk', 'motorway'], color: C.primary, w: [1.4, 5, 17], min: 8 },
];

function roadLayers(kind, filterExtra) {
  const casings = [];
  const fills = [];
  for (const r of roads) {
    const filter = ['all', classIs(...r.classes), filterExtra];
    casings.push({
      id: `${kind}-${r.id}-casing`,
      type: 'line',
      source: 'openmaptiles',
      'source-layer': 'transportation',
      minzoom: Math.max(r.min, 13),
      filter,
      layout: { 'line-cap': kind === 'bridge' ? 'butt' : 'round', 'line-join': 'round' },
      paint: {
        'line-color': C.casing,
        'line-width': zoom(12, r.w[0] + 1, 15, r.w[1] + 2, 18, r.w[2] + 3),
      },
    });
    fills.push({
      id: `${kind}-${r.id}`,
      type: 'line',
      source: 'openmaptiles',
      'source-layer': 'transportation',
      minzoom: r.min,
      filter,
      layout: { 'line-cap': 'round', 'line-join': 'round' },
      paint: {
        'line-color': r.color,
        'line-width': zoom(12, r.w[0], 15, r.w[1], 18, r.w[2]),
      },
    });
  }
  return [...casings, ...fills];
}

// Category colours for places, like the dots on commercial maps.
const poiColor = [
  'match',
  ['get', 'class'],
  ['hospital', 'doctors', 'dentist', 'pharmacy', 'veterinary'], '#e8676b',
  ['school', 'college', 'library', 'kindergarten'], '#b48ae0',
  ['place_of_worship', 'religious_christian'], '#d9b36c',
  ['park', 'garden', 'playground', 'pitch', 'stadium', 'sports', 'swimming', 'golf'], '#4fbf86',
  ['restaurant', 'fast_food', 'cafe', 'bar', 'beer', 'ice_cream', 'bakery'], '#f0954d',
  ['shop', 'grocery', 'clothing_store', 'butcher', 'alcohol_shop', 'hairdresser',
    'laundry', 'furniture', 'florist', 'gift', 'car', 'bicycle'], '#5aa7e6',
  ['town_hall', 'police', 'fire_station', 'post', 'prison', 'embassy', 'office'], '#8fa3b8',
  ['bus', 'fuel', 'parking', 'railway', 'airport', 'ferry'], '#4cc3d9',
  ['lodging', 'campsite'], '#e07fb3',
  ['bank', 'atm'], '#62c4a8',
  '#9aa5b1',
];
const importantPoi = classIs(
  'hospital', 'school', 'college', 'place_of_worship', 'town_hall', 'police',
  'fire_station', 'bus', 'stadium', 'park', 'fuel', 'bank', 'post', 'lodging',
  'attraction', 'museum', 'library', 'cemetery', 'market',
);

const style = {
  version: 8,
  name: 'Zamora noche detallado · Ztaxi',
  glyphs: 'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf',
  sources: {
    openmaptiles: {
      type: 'vector',
      url: 'https://tiles.openfreemap.org/planet',
      attribution:
        '<a href="https://openfreemap.org/">OpenFreeMap</a> © <a href="https://openmaptiles.org/">OpenMapTiles</a> © <a href="https://www.openstreetmap.org/copyright">OpenStreetMap contributors</a>',
    },
    terrain: {
      type: 'raster-dem',
      tiles: ['https://s3.amazonaws.com/elevation-tiles-prod/terrarium/{z}/{x}/{y}.png'],
      encoding: 'terrarium',
      tileSize: 256,
      maxzoom: 14,
      attribution:
        'Relieve: <a href="https://registry.opendata.aws/terrain-tiles/">Terrain Tiles</a> (Mapzen, AWS Open Data)',
    },
  },
  layers: [
    { id: 'background', type: 'background', paint: { 'background-color': C.land } },

    // Ground: what the land is used for, so blocks and areas are recognisable.
    {
      id: 'landcover', type: 'fill', source: 'openmaptiles', 'source-layer': 'landcover',
      paint: {
        'fill-color': ['match', ['get', 'class'],
          'wood', C.wood, 'forest', C.wood, 'grass', C.grass, 'farmland', C.farmland,
          'wetland', C.grass, 'sand', '#2b2a25', C.grass],
        'fill-opacity': 0.9,
      },
    },
    {
      id: 'landuse', type: 'fill', source: 'openmaptiles', 'source-layer': 'landuse',
      paint: {
        'fill-color': ['match', ['get', 'class'],
          ['residential', 'suburb', 'neighbourhood'], C.residential,
          ['commercial', 'retail'], C.commercial,
          ['industrial', 'garages', 'railway'], C.industrial,
          ['school', 'college', 'university', 'kindergarten', 'library'], C.education,
          'hospital', C.hospital, 'cemetery', C.cemetery,
          ['stadium', 'pitch'], C.pitch, ['playground', 'park'], C.park,
          'quarry', '#29272a', C.residential],
      },
    },
    {
      id: 'park', type: 'fill', source: 'openmaptiles', 'source-layer': 'park',
      paint: { 'fill-color': C.park, 'fill-opacity': 0.85 },
    },
    {
      id: 'park-outline', type: 'line', source: 'openmaptiles', 'source-layer': 'park',
      minzoom: 13,
      paint: { 'line-color': C.parkEdge, 'line-width': zoom(13, 0.5, 18, 2) },
    },

    // Relief: Zamora sits between hills; shading makes them readable.
    {
      id: 'hillshade', type: 'hillshade', source: 'terrain', maxzoom: 17,
      paint: {
        'hillshade-exaggeration': ['interpolate', ['linear'], ['zoom'], 10, 0.5, 15, 0.3, 17, 0.12],
        'hillshade-shadow-color': '#06090c',
        'hillshade-highlight-color': '#3d4a57',
        'hillshade-accent-color': '#0b1015',
      },
    },

    // Water.
    {
      id: 'water', type: 'fill', source: 'openmaptiles', 'source-layer': 'water',
      filter: notTunnel,
      paint: { 'fill-color': C.water },
    },
    {
      id: 'water-edge', type: 'line', source: 'openmaptiles', 'source-layer': 'water',
      minzoom: 14, filter: notTunnel,
      paint: { 'line-color': C.waterEdge, 'line-width': 1 },
    },
    {
      id: 'waterway', type: 'line', source: 'openmaptiles', 'source-layer': 'waterway',
      filter: notTunnel,
      layout: { 'line-cap': 'round', 'line-join': 'round' },
      paint: {
        'line-color': C.waterway,
        'line-width': zoom(
          10, ['match', ['get', 'class'], 'river', 1, 0.3],
          14, ['match', ['get', 'class'], 'river', 3, 0.8],
          18, ['match', ['get', 'class'], 'river', 14, 4],
        ),
      },
    },

    // Buildings with a soft offset shadow: the city's blocks show their shape.
    {
      id: 'building-shadow', type: 'fill', source: 'openmaptiles', 'source-layer': 'building',
      minzoom: 15,
      paint: {
        'fill-color': C.buildingShadow,
        'fill-translate': ['interpolate', ['linear'], ['zoom'], 15, ['literal', [0.6, 0.6]], 18, ['literal', [2.5, 2.5]]],
        'fill-opacity': ['interpolate', ['linear'], ['zoom'], 15, 0, 16, 0.8],
      },
    },
    {
      id: 'building', type: 'fill', source: 'openmaptiles', 'source-layer': 'building',
      minzoom: 14,
      paint: {
        'fill-color': C.building,
        'fill-outline-color': C.buildingEdge,
        'fill-opacity': ['interpolate', ['linear'], ['zoom'], 14, 0.4, 16, 1],
      },
    },

    // Paths and steps (common on Zamora's slopes), drawn dashed.
    {
      id: 'path', type: 'line', source: 'openmaptiles', 'source-layer': 'transportation',
      minzoom: 15, filter: ['all', classIs('path'), notTunnel],
      layout: { 'line-join': 'round' },
      paint: {
        'line-color': C.path,
        'line-width': zoom(15, 0.8, 18, 2.2),
        'line-dasharray': ['literal', [2, 1.5]],
      },
    },

    ...roadLayers('road', ['all', notTunnel, ['!', isBridge]]),
    ...roadLayers('bridge', isBridge),
    {
      id: 'rail', type: 'line', source: 'openmaptiles', 'source-layer': 'transportation',
      minzoom: 13, filter: classIs('rail', 'transit'),
      paint: { 'line-color': C.rail, 'line-width': zoom(13, 1, 18, 3) },
    },
    {
      id: 'oneway', type: 'symbol', source: 'openmaptiles', 'source-layer': 'transportation',
      minzoom: 17, filter: ['all', ['==', ['get', 'oneway'], 1], classIs('minor', 'tertiary', 'secondary', 'primary')],
      layout: {
        'symbol-placement': 'line', 'symbol-spacing': 120, 'text-field': '→',
        'text-font': font('Bold'), 'text-size': 12, 'text-keep-upright': false,
      },
      paint: { 'text-color': '#6e7b89' },
    },

    // Labels.
    {
      id: 'housenumber', type: 'symbol', source: 'openmaptiles', 'source-layer': 'housenumber',
      minzoom: 18,
      layout: { 'text-field': ['get', 'housenumber'], 'text-font': font('Regular'), 'text-size': 10 },
      paint: { 'text-color': '#7b8794', 'text-halo-color': C.halo, 'text-halo-width': 1 },
    },
    {
      id: 'water-name', type: 'symbol', source: 'openmaptiles', 'source-layer': 'waterway',
      minzoom: 13, filter: classIs('river', 'stream'),
      layout: {
        'symbol-placement': 'line', 'text-field': name, 'text-font': font('Italic'),
        'text-size': ['interpolate', ['linear'], ['zoom'], 13, 11, 17, 14],
        'text-letter-spacing': 0.1, 'symbol-spacing': 350,
      },
      paint: { 'text-color': C.waterLabel, 'text-halo-color': C.halo, 'text-halo-width': 1.2 },
    },
    {
      id: 'street-name-minor', type: 'symbol', source: 'openmaptiles', 'source-layer': 'transportation_name',
      minzoom: 15.5, filter: classIs('minor', 'service', 'tertiary'),
      layout: {
        'symbol-placement': 'line', 'text-field': name, 'text-font': font('Regular'),
        'text-size': ['interpolate', ['linear'], ['zoom'], 15.5, 10, 18, 13],
        'symbol-spacing': 300,
      },
      paint: { 'text-color': C.labelSoft, 'text-halo-color': C.halo, 'text-halo-width': 1.5 },
    },
    {
      id: 'street-name-major', type: 'symbol', source: 'openmaptiles', 'source-layer': 'transportation_name',
      minzoom: 13.5, filter: classIs('secondary', 'primary', 'trunk', 'motorway'),
      layout: {
        'symbol-placement': 'line', 'text-field': name, 'text-font': font('Bold'),
        'text-size': ['interpolate', ['linear'], ['zoom'], 13.5, 10, 18, 14],
        'symbol-spacing': 350,
      },
      paint: { 'text-color': '#d3c6a8', 'text-halo-color': C.halo, 'text-halo-width': 1.5 },
    },
    {
      id: 'poi-dot', type: 'circle', source: 'openmaptiles', 'source-layer': 'poi',
      minzoom: 15, filter: ['any', importantPoi, ['>=', ['zoom'], 16.5]],
      paint: {
        'circle-color': poiColor,
        'circle-radius': ['interpolate', ['linear'], ['zoom'], 15, 3, 18, 6],
        'circle-stroke-color': C.halo,
        'circle-stroke-width': 1.5,
      },
    },
    {
      id: 'poi-name', type: 'symbol', source: 'openmaptiles', 'source-layer': 'poi',
      minzoom: 15.5, filter: ['all', ['has', 'name'], ['any', importantPoi, ['>=', ['zoom'], 17]]],
      layout: {
        'text-field': name, 'text-font': font('Regular'),
        'text-size': ['interpolate', ['linear'], ['zoom'], 15.5, 10, 18, 12],
        'text-anchor': 'left', 'text-offset': ['literal', [0.75, 0]], 'text-max-width': 8,
        'text-padding': 4,
      },
      paint: { 'text-color': poiColor, 'text-halo-color': C.halo, 'text-halo-width': 1.5 },
    },
    {
      id: 'peak', type: 'symbol', source: 'openmaptiles', 'source-layer': 'mountain_peak',
      minzoom: 11, filter: ['has', 'name'],
      layout: {
        'text-field': ['concat', '▲ ', name], 'text-font': font('Italic'), 'text-size': 11,
        'text-anchor': 'top',
      },
      paint: { 'text-color': C.peak, 'text-halo-color': C.halo, 'text-halo-width': 1.2 },
    },
    {
      id: 'neighbourhood', type: 'symbol', source: 'openmaptiles', 'source-layer': 'place',
      minzoom: 12.5, maxzoom: 17, filter: classIs('neighbourhood', 'suburb', 'quarter', 'hamlet', 'village', 'isolated_dwelling'),
      layout: {
        'text-field': ['upcase', name], 'text-font': font('Bold'),
        'text-size': ['interpolate', ['linear'], ['zoom'], 12.5, 10, 16, 13],
        'text-letter-spacing': 0.15, 'text-max-width': 7,
      },
      paint: { 'text-color': '#8794a2', 'text-halo-color': C.halo, 'text-halo-width': 1.5 },
    },
    {
      id: 'town', type: 'symbol', source: 'openmaptiles', 'source-layer': 'place',
      maxzoom: 15, filter: classIs('city', 'town'),
      layout: {
        'text-field': name, 'text-font': font('Bold'),
        'text-size': ['interpolate', ['linear'], ['zoom'], 10, 14, 14, 20],
      },
      paint: { 'text-color': '#e3e8ed', 'text-halo-color': C.halo, 'text-halo-width': 2 },
    },
  ],
};

fs.writeFileSync(process.argv[2], JSON.stringify(style, null, 2) + '\n');
console.log(`${style.layers.length} layers written to ${process.argv[2]}`);
