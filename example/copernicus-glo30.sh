#!/bin/bash

# Geospatial Dataset Processing Workflow
# Copyright (C) 2022-2023, University of Saskatchewan
# Copyright (C) 2023-2026, University of Calgary
#
# This file is part of the Geospatial Dataset Processing Workflow
#
# This program is free software: you can redistribute it and/or modify
# it under the terms of the GNU General Public License as published by
# the Free Software Foundation, either version 3 of the License, or
# (at your option) any later version.
#
# This program is distributed in the hope that it will be useful,
# but WITHOUT ANY WARRANTY; without even the implied warranty of
# MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
# GNU General Public License for more details.
#
# You should have received a copy of the GNU General Public License
# along with this program.  If not, see <http://www.gnu.org/licenses/>.

# This is a simple example to subset the Copernicus GLO-30 DEM and extract
# common statistics for the extents of pfaf 71 - Saskatchewan-Nelson System
# catchments of MERIT-Basins.
#
# If you have a Shapefile containing polygons, you may able to use
# the `--shape-file` argument to provide the Shapefile instead of spatial
# limits.
#
# If you would like to extract zonal statistics out of polygons, you can
# use the following options as an example:
#    --stat="mean,min,max,median,quantile" \
#    --quantile="0.1,0.5,0.9" \

# Always call the script in the root directory of this repository
cd ..
echo "The current directory is: $(pwd)"

# implement subsetting and zonal statistics for the GLO-30 DEM
./extract-gis.sh --dataset="copernicus-glo30" \
  --dataset-dir="/project/rrg-alpie/data/geospatial-data/copernicus/glo-30/" \
  --variable="dem" \
  --shape-file="/project/rrg-alpie/data/misc-data/MERIT-Basins/MERIT_Hydro_v07_Basins_v01/pfaf_level_02/cat_pfaf_71_MERIT_Hydro_v07_Basins_v01.shp" \
  --fid="COMID" \
  --stat="mean,min,max" \
  --print-geotiff=true \
  --output-dir="$HOME/scratch/copernicus-glo30-test/" \
  --prefix="copernicus_glo30_test_" \
  --cache='$SLURM_TMPDIR' \
  -j;
