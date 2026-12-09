#!/bin/bash
# GIS Data Processing Workflow
# Copyright (C) 2023-2026, University of Calgary
# Copyright (C) 2022, University of Saskatchewan
#
# This file is part of GIS Data Processing Workflow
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

# =========================
# Credits and contributions
# =========================
# 1. Parts of the code are taken from https://www.shellscript.sh/tips/getopt/index.html
# 2. General ideas of GeoTIFF subsetting are taken from https://github.com/CH-Earth/CWARHM
#    developed mainly by Wouter Knoben (hence the header copyright credit). See the preprint
#    at: https://www.essoar.org/doi/10.1002/essoar.10509195.1


# ================
# General comments
# ================
# * All variables are camelCased for distinguishing from function names;
# * function names are all in lower_case with words seperated by underscore for legibility;
# * shell style is based on Google Open Source Projects'
#   Style Guide: https://google.github.io/styleguide/shellguide.html


# ===============
# Usage Functions
# ===============
short_usage() {
  echo "usage: $(basename $0) -cio DIR -v var1[,var2[...]] -p STR [-r INT] [-se DATE] [-ln REAL,REAL] [-f PATH] [-F STR] [-t BOOL] [-a stat1[,stat2,[...]] [-u BOOL] [-q q1[,q2[...]]]]"
}


# argument parsing using getopt - WORKS ONLY ON LINUX BY DEFAULT
parsedArguments=$(
  getopt --alternative \
  --name "copernicus-glo30" \
  -o i:o:v:r:s:e:l:n:f:F:t:a:u:q:p:c:L: \
  --long dataset-dir:,output-dir:,variable:, \
  --long crs:,start-date:,end-date:,lat-lims:, \
  --long lon-lims:,shape-file:,fid:, \
  --long print-geotiff:,stat:,include-na:, \
  --long quantile:,prefix:,cache:, \
  --long lib-path: -- "$@"
)
validArguments=$?
if [ "$validArguments" != "0" ]; then
  short_usage;
  exit 1;
fi

# check if no options were passed
if [ $# -eq 0 ]; then
  echo "$(basename $0): ERROR! arguments missing";
  exit 1;
fi

# check long and short options passed
eval set -- "$parsedArguments"
while :
do
  case "$1" in
    -i | --dataset-dir)   geotiffDir="$2"      ; shift 2 ;; # required
    -o | --output-dir)    outputDir="$2"       ; shift 2 ;; # required
    -v | --variable)      variables="$2"       ; shift 2 ;; # required
    -r | --crs)           crs="$2"             ; shift 2 ;; # required
    -s | --start-date)    startDate="$2"       ; shift 2 ;; # redundant - added for compatibility
    -e | --end-date)      endDate="$2"         ; shift 2 ;; # redundant - added for compatibility
    -l | --lat-lims)      latLims="$2"         ; shift 2 ;; # required - could be redundant
    -n | --lon-lims)      lonLims="$2"         ; shift 2 ;; # required - could be redundant
    -f | --shape-file)    shapefile="$2"       ; shift 2 ;; # required - could be redundant
    -F | --fid)           fid="$2"             ; shift 2 ;; # optional
    -t | --print-geotiff) printGeotiff="$2"    ; shift 2 ;; # required
    -a | --stat)          stats="$2"           ; shift 2 ;; # optional
    -u | --include-na)    includeNA="$2"       ; shift 2 ;; # required
    -q | --quantile)      quantiles="$2"       ; shift 2 ;; # optional
    -p | --prefix)        prefix="$2"          ; shift 2 ;; # required
    -c | --cache)         cache="$2"           ; shift 2 ;; # required
    -L | --lib-path)      renvCache="$2"       ; shift 2 ;; # required

    # -- means the end of the arguments; drop this, and break out of the while loop
    --) shift; break ;;

    # in case of invalid option
    *)
      echo "$(basename $0): ERROR! invalid option '$1'";
      short_usage; exit 1 ;;
  esac
done

# check if $ensemble is provided
if [[ -n "$startDate" ]] || [[ -n "$endDate" ]]; then
  echo "$(basename $0): ERROR! redundant argument (time extents) provided";
  exit 1;
fi

# the prefix is a required argument and has no default value
if [[ -z "$prefix" ]]; then
  echo "$(basename $0): ERROR! --prefix is required";
  short_usage;
  exit 1;
fi

# the variable argument is required and has no default value
if [[ -z "$variables" ]]; then
  echo "$(basename $0): ERROR! --variable is required";
  short_usage;
  exit 1;
fi

# parse comma-delimited variables
IFS=',' read -ra variables <<< "${variables}"

# validate and normalise the requested variables
variablesMod=()
for var in "${variables[@]}"; do
  case "${var,,}" in
    "dem" | "edm" | "flm" | "hem" | "wbm")
      variablesMod+=("${var,,}")
      ;;
    *)
      echo "$(basename $0): ERROR! invalid variable '$var'"
      echo "$(basename $0): valid variables are: dem, edm, flm, hem, wbm"
      exit 1;
      ;;
  esac
done


# =====================
# Necessary Assumptions
# =====================
# TZ to be set to UTC to avoid invalid dates due to Daylight Saving
alias date='TZ=UTC date'
# expand aliases for the one stated above
shopt -s expand_aliases

# necessary hard-coded paths
exactextractrCache="${renvCache}/exact-extract-env" # exactextractr renv cache path
renvPackagePath="${renvCache}/renv_1.1.1.tar.gz" # renv_1.1.1 source path
gistoolPath="$(dirname $0)/../../../../../" # gistool's path


# ==========================
# Necessary Global Variables
# ==========================
# the structure of the original file names is as follows:
#     Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_DEM/
#       Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_DEM.tif
#       AUXFILES/
#         Copernicus_DSM_COG_10_%{N|S}%{lat}_00_%{E|W}%{lon}_00_%{var}.tif
# where %{var} is one of EDM, FLM, HEM, or WBM.
tilePrefix="Copernicus_DSM_COG_10_"


# =================
# Useful One-liners
# =================
# sorting a comma-delimited string of real numbers
sort_comma_delimited () { IFS=',' read -ra arr <<< "$*"; echo ${arr[*]} | tr " " "\n" | sort -n | tr "\n" " "; }

# floor a real number without relying on external arbitrary-precision tools
floor_coord () {
  awk -v value="$1" 'BEGIN {
    intValue = int(value);
    if (value < 0 && value != intValue) {
      intValue = intValue - 1;
    }
    printf "%d", intValue;
  }'
}

# Copernicus northing format, e.g. N44 or S12
tile_northing () {
  local lat="$1"
  if (( lat < 0 )); then
    printf "S%02d" $(( -lat ))
  else
    printf "N%02d" "$lat"
  fi
}

# Copernicus easting format, e.g. E006 or W105
tile_easting () {
  local lon="$1"
  if (( lon < 0 )); then
    printf "W%03d" $(( -lon ))
  else
    printf "E%03d" "$lon"
  fi
}

# log date format
logDate () { echo "($(date +"%Y-%m-%d %H:%M:%S")) "; }


# ================
# Useful functions
# ================

#######################################
# Extract ESRI Shapefile extents
#
# Globals:
#   lonLims: longitude limits in
#            lat/lon system
#   latLims: latitude limits in
#            lat/lon system
#
# Arguments:
#   shapefilePath: path to the ESRI
#                  Shapefile
#   destProj4: destination projection,
#              (optional)
#
# Outputs:
#   updates $lonLims and $latLims
#######################################
extract_shapefile_extents () {
  # local variables
  local shapefileExtents # ogrinfo output containing ESRI Shapefile extents
  local leftBottomLims # left bottom coordinates (min lon, min lat)
  local rightTopLims # top right coordinates (max lon, max lat)

  # global variables
  # - $sourceProj4

  # reading arguments
  local shapefilePath=$1
  local destProj4=$2

  # extract PROJ.4 string for $shapefilePath
  sourceProj4=$(ogrinfo -al -so "$shapefilePath" | grep "PROJ\\.4" | awk -F': ' '{print $2}')

  # if $sourceProj4 is missing, assign EPSG:4326 as default value and warn
  if [[ -z "$sourceProj4" ]]; then
    sourceProj4="EPSG:4326"
    echo "$(logDate)$(basename $0): WARNING! Assuming EPSG:4326 for the" \
         "input ESRI Shapefile to extract the extents"
  fi

  # if $destProj4 provided, reproject and extract extent in the new
  # projection
  if [[ -n $destProj4 && "$destProj4" != "$sourceProj4" ]]; then
    # temporary shapefile's path
    tempShapefile="${cache}/temp_reprojected.shp"

    # reproject ESRI shapefile to $destProj4
    ogr2ogr \
      -s_srs "$sourceProj4" \
      -t_srs "$destProj4" \
      "${tempShapefile}" "${shapefilePath}"

    # assign the path of the projected file as the $shapefilePath
    shapefilePath="${tempShapefile}"
  fi

  # extract the shapefile extent
  IFS=' ' read -ra shapefileExtents <<< "$(ogrinfo -so -al "$shapefilePath" | sed 's/[),(]//g' | grep Extent)"

  # transform limits and assigning to relevant variables
  IFS=' ' read -ra lowerLeftLims <<< "$(echo "${shapefileExtents[@]:1:2}")"
  IFS=' ' read -ra upperRightLims <<< "$(echo "${shapefileExtents[@]:4:5}")"

  # define $latLims and $lonLims from $shapefileExtents
  lonLims="${lowerLeftLims[0]},${upperRightLims[0]}"
  latLims="${lowerLeftLims[1]},${upperRightLims[1]}"
}

#######################################
# Select Copernicus tiles overlapping
# the requested latitude/longitude
# extents
#
# Globals:
#   latMinInt: smallest latitude tile
#              index
#   latMaxInt: largest latitude tile
#             index
#   lonMinInt: smallest longitude
#              tile index
#   lonMaxInt: largest longitude tile
#             index
#   tilePrefix: Copernicus tile prefix
#   geotiffDir: dataset root directory
#
# Arguments:
#   var: variable name
#   listFile: file to write tile
#             paths to
#
# Outputs:
#   number of matching tiles
#######################################
select_tiles () {
  # local variables
  local var="$1"
  local listFile="$2"
  local lat
  local lon
  local tileName
  local tilePath
  local tileCount=0
  local latSeq
  local lonSeq

  # create an empty file list
  : > "$listFile"

  # create sequences of one-degree tile indices
  latSeq=($(seq "$latMinInt" 1 "$latMaxInt"))
  lonSeq=($(seq "$lonMinInt" 1 "$lonMaxInt"))

  for lat in "${latSeq[@]}"; do
    for lon in "${lonSeq[@]}"; do
      # build the Copernicus tile name
      tileName="${tilePrefix}$(tile_northing "$lat")_00_$(tile_easting "$lon")_00_DEM"

      # build the path of the requested variable
      if [[ "$var" == "dem" ]]; then
        tilePath="${geotiffDir}/${tileName}/${tileName}.tif"
      else
        tilePath="${geotiffDir}/${tileName}/AUXFILES/${tileName%_DEM}_${var^^}.tif"
      fi

      # only include tiles that exist
      if [[ -f "$tilePath" ]]; then
        echo "$tilePath" >> "$listFile"
        tileCount=$((tileCount + 1))
      fi
    done
  done

  echo "$tileCount"
}

#######################################
# Build a VRT from all Copernicus
# tiles overlapping the requested
# extents
#
# Globals:
#   cache: cache directory
#
# Arguments:
#   var: variable name
#
# Outputs:
#   path of the generated VRT
#######################################
build_vrt () {
  # local variables
  local var="$1"
  local listFile="$cache/copernicus_glo30_${var}_tiles.txt"
  local vrtPath="$cache/copernicus_glo30_${var}.vrt"
  local tileCount

  # select the matching tiles
  tileCount=$(select_tiles "$var" "$listFile")

  # stop if no tile was found for the requested extents
  if [[ "$tileCount" -eq 0 ]]; then
    echo "$(logDate)$(basename $0): ERROR! no Copernicus GLO-30 '$var'" \
         "tiles found for the requested extents" >&2
    return 1
  fi

  # build the VRT
  echo "$(logDate)$(basename $0): building a VRT from $tileCount '$var'" \
       "tile(s) under $cache" >&2
  if ! gdalbuildvrt -resolution highest \
    -input_file_list "$listFile" \
    "$vrtPath" \
    > /dev/null; then
    echo "$(logDate)$(basename $0): ERROR! failed to build a VRT for '$var'" >&2
    return 1
  fi

  echo "$vrtPath"
}

#######################################
# subset a Copernicus VRT
#
# Globals:
#   latLims: comma-delimited latitude
#            limits
#   lonLims: comma-delimited longitude
#            limits
#
# Arguments:
#   sourceVrt: source VRT file
#   destPath: destination path (inclu-
#             ding file name)
#
# Outputs:
#   one subset GeoTIFF under $destPath
#######################################
subset_geotiff () {
  # local variables
  local latMin
  local latMax
  local lonMin
  local lonMax
  local sortedLats
  local sortedLons
  # reading arguments
  local sourceVrt="$1"
  local destPath="$2"

  # extracting minimum and maximum of latitude and longitude respectively
  ## latitude
  sortedLats=($(sort_comma_delimited "$latLims"))
  latMin="${sortedLats[0]}"
  latMax="${sortedLats[1]}"
  ## longitude
  sortedLons=($(sort_comma_delimited "$lonLims"))
  lonMin="${sortedLons[0]}"
  lonMax="${sortedLons[1]}"

  # subset based on lat/lon - flush to disk at 500MB
  gdal_translate --config GDAL_CACHEMAX 500 \
    -co COMPRESS="DEFLATE" \
    -co BIGTIFF="YES" \
    -projwin "$lonMin" "$latMax" "$lonMax" "$latMin" \
    "${sourceVrt}" "${destPath}" \
    > /dev/null
}


# ===============
# Data Processing
# ===============
# display info
echo "$(logDate)$(basename $0): processing Copernicus GLO-30 GeoTIFF(s)..."

# make the cache directory
echo "$(logDate)$(basename $0): creating cache directory under $cache"
mkdir -p "$cache"

# make the output directory
echo "$(logDate)$(basename $0): creating output directory under $outputDir"
mkdir -p "$outputDir"

# if shapefile is provided extract the extents from it
if [[ -n $shapefile ]]; then
  extract_shapefile_extents "${shapefile}" "EPSG:4326"
else
  # either a shapefile or both spatial limits are required
  if [[ -z $latLims ]] || [[ -z $lonLims ]]; then
    echo "$(basename $0): ERROR! either --shape-file or both --lat-lims" \
         "and --lon-lims must be provided"
    exit 1;
  fi
fi

# convert the extents to one-degree tile indices
sortedLats=($(sort_comma_delimited "$latLims"))
sortedLons=($(sort_comma_delimited "$lonLims"))
latMinInt=$(floor_coord "${sortedLats[0]}")
latMaxInt=$(floor_coord "${sortedLats[1]}")
lonMinInt=$(floor_coord "${sortedLons[0]}")
lonMaxInt=$(floor_coord "${sortedLons[1]}")

# build the VRTs and subset the requested variables
for var in "${variablesMod[@]}"; do
  vrtPath=$(build_vrt "$var") || exit 1

  if [[ "${printGeotiff,,}" == "true" ]]; then
    echo "$(logDate)$(basename $0): subsetting '$var' GeoTIFF under $outputDir"
    subset_geotiff "$vrtPath" "$outputDir/${prefix}${var}.tif"
  fi
done

# make R renv project directory
if [[ -n "$shapefile" ]] && [[ -n $stats ]]; then
  echo "$(logDate)$(basename $0): extracting stats under $outputDir"
  mkdir -p "$cache/r-virtual-env/"
  virtualEnvPath="$cache/r-virtual-env/"
  cp "${gistoolPath}/etc/renv/renv.lock" "$virtualEnvPath"

  tempInstallPath="$cache/r-packages"
  mkdir -p "$tempInstallPath"
  export R_LIBS_USER="$tempInstallPath"

  for var in "${variablesMod[@]}"; do
    Rscript "${gistoolPath}/etc/scripts/stats.R" \
      "$tempInstallPath" \
      "$exactextractrCache" \
      "$renvPackagePath" \
      "$virtualEnvPath" \
      "$virtualEnvPath" \
      "${virtualEnvPath}/renv.lock" \
      "$cache/copernicus_glo30_${var}.vrt" \
      "$shapefile" \
      "$outputDir/${prefix}stats_${var}.csv" \
      "$stats" \
      "$includeNA" \
      "$quantiles" \
      "$fid" >> "${outputDir}/${prefix}stats_${var}.log" 2>&1
  done
fi

# remove unnecessary files
mkdir -p "$HOME/empty_dir"
echo "$(logDate)$(basename $0): deleting temporary files from $cache"
rsync --quiet -aP --delete "$HOME/empty_dir/" "$cache"
rm -r "$cache"
echo "$(logDate)$(basename $0): temporary files from $cache are removed"
echo "$(logDate)$(basename $0): results are produced under $outputDir"
