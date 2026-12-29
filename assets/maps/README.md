# Navigation map style

`navigation.json` adapts OpenFreeMap Liberty. The palette, road widths and label colors are customized for this application. The upstream style and its license information are available at https://github.com/hyperknot/openfreemap-styles. See `OPENFREEMAP_LICENSE.md` for upstream credits and licenses.

Map data is from OpenStreetMap contributors and OpenMapTiles. The public OpenFreeMap service supplies the vector tiles, glyphs and sprites.

To regenerate the style, download https://tiles.openfreemap.org/styles/liberty as a JSON file and run `node scripts/build_navigation_style.mjs path/to/liberty.json` from the project root.
