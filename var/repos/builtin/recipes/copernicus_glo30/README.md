# `copernicus-glo30` Geospatial Dataset
In this file, the necessary technical details of the dataset is explained.

## Location of the `copernicus-glo30` Dataset Files
The `copernicus-glo30` geospatial dataset files are located under the following directory accessible from the Digital Research Alliance of Canada (DRA, formerly Compute Canada) Fir cluster:

```console
/project/rrg-alpie/data/geospatial-data/copernicus/glo-30 # rrg-alpie allocation
```

And the structure of the files is as following:

```console
/project/rrg-alpie/data/geospatial-data/copernicus/glo-30
├── blacklist.txt
├── geometry.txt
├── readme.html
├── tileList.txt
└── Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_DEM
    ├── Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_DEM.tif
    ├── AUXFILES
    │   ├── Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_EDM.tif
    │   ├── Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_FLM.tif
    │   ├── Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_HEM.tif
    │   └── Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_WBM.tif
    ├── INFO
    └── PREVIEW
```

The data are provided as Cloud Optimized GeoTIFFs (COGs) on a one-degree tile
grid. For example, the `Copernicus_DSM_COG_10_N06_00_E000_00_DEM` tile
contains:

```console
Copernicus_DSM_COG_10_N06_00_E000_00_DEM
├── Copernicus_DSM_COG_10_N06_00_E000_00_DEM.tif
├── AUXFILES
├── INFO
└── PREVIEW
```

The `copernicus-glo30` recipe selects only the tiles overlapping the requested
spatial extents, builds a temporary VRT from those tiles, and then subsets the
VRT to the requested extents. This avoids processing all ~26,450 tiles for
every request.

## Spatial and Temporal Extents

The spatial extent of this dataset covers land areas from approximately
`-180` to `+180` degrees longitude and `-90` to `+90` degrees latitude. Ocean
areas do not have tiles, and a small number of land tiles are not available
in the public GLO-30 release. This dataset is static and does not vary with
time.

## Dataset Variables
This variables of this dataset are detailed in the table below:

|#      |Variable Name (used in `gistool`)      |Description                    |Comments       |
|-------|---------------------------------------|-------------------------------|---------------|
|1      |`dem`                                  |Digital Surface Model (DSM)    |Metres         |
|2      |`edm`                                  |Editing mask                   |`Byte`         |
|3      |`flm`                                  |Filling mask                   |`Byte`         |
|4      |`hem`                                  |Height error mask              |`Float32`      |
|5      |`wbm`                                  |Water body mask                |`Byte`         |

The `copernicus-glo30` recipe expects `--variable` to be provided explicitly.
There is no default variable. Multiple variables can be comma-delimited, for
example `--variable="dem,hem"`.

Both `--prefix` and `--variable` are required arguments. `--prefix` is
prepended to the output file names and has no default value.

## Citation
Copernicus Digital Elevation Model, European Space Agency (ESA),
[https://doi.org/10.5270/ESA-c5d3d65](https://doi.org/10.5270/ESA-c5d3d65).

The original COG tile collection is described on the
[AWS Open Data Registry](https://registry.opendata.aws/copernicus-dem/).
