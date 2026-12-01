#!/bin/bash
# XDS processing script
#
# Bash port of the SSRL tcsh script autoxds (original kept as autoxds.tcsh.orig).
# Written to run with the bash 3.2 that ships with macOS as well as with Linux bash.
#
#To do:
#check that images used in spotrange exist in disk,

# ---------------------------------------------------------------------------
# Site configuration. Each value can be overridden from the environment, e.g.
#   XDS_HOME=/some/dir autoxds.sh image_0001.cbf
# ---------------------------------------------------------------------------
# Directory of this script (used to find the helper scripts and for MAD reruns)
SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
SCRIPT_PATH="${SCRIPT_DIR}/$(basename "$0")"

# Where xds_par and xscale_par live
XDS_BIN="${XDS_BIN:-/usr/local/bin}"
# Where pointless, aimless, and truncate live
CCP4_BIN="${CCP4_BIN:-/Applications/ccp4-9.0/ccp4-9/bin}"
# Directory that holds the plugins that let XDS read Eiger HDF5 images on a Mac.
# Set XDS_H5_PLUGIN to the full path of a plugin to override the choice made below.
XDS_PLUGIN_DIR="${XDS_PLUGIN_DIR:-/usr/local/lib64}"

# Add the XDS directory to the PATH when xds_par is not already found
if ! command -v xds_par > /dev/null 2>&1; then
    if [ -x "${XDS_BIN}/xds_par" ]; then
        PATH="${XDS_BIN}:${PATH}"
        export PATH
    fi
fi

# Set up CCP4 when pointless is not already found
if ! command -v pointless > /dev/null 2>&1; then
    if [ -f "${CCP4_BIN}/ccp4.setup-sh" ]; then
        source "${CCP4_BIN}/ccp4.setup-sh" > /dev/null
    elif [ -d "${CCP4_BIN}" ]; then
        PATH="${CCP4_BIN}:${PATH}"
        export PATH
    fi
fi

XDS_PATH=$(command -v xds_par)
if [ -z "$XDS_PATH" ]; then
    echo "xds_par cannot be found on this computer. Make sure that it is on your PATH or set XDS_BIN to its directory."
    exit
fi

# Plugin that lets XDS read Eiger HDF5 images. The plugin has to match the
# processor type of xds_par itself (an Intel xds_par cannot load an arm64 plugin),
# so on a Mac the choice follows the xds_par binary. Elsewhere, the SSRL path is used.
if [ -z "$XDS_H5_PLUGIN" ]; then
    if [ "$(uname -s)" == "Darwin" ]; then
        xds_arch=$(file -L "$XDS_PATH" 2> /dev/null)
        case "$xds_arch" in
            *arm64*)  XDS_H5_PLUGIN="${XDS_PLUGIN_DIR}/durin-plugin-Apple-arm64.so" ;;
            *x86_64*) XDS_H5_PLUGIN="${XDS_PLUGIN_DIR}/durin-plugin.so" ;;
            *)
                if [ "$(uname -m)" == "arm64" ]; then
                    XDS_H5_PLUGIN="${XDS_PLUGIN_DIR}/durin-plugin-Apple-arm64.so"
                else
                    XDS_H5_PLUGIN="${XDS_PLUGIN_DIR}/durin-plugin.so"
                fi
                ;;
        esac
    else
        XDS_H5_PLUGIN="/home/sw/XDS/plugin/durin-plugin.so"
    fi
fi

# Location of the helper scripts find_img.pl, calc_origin.pl, get_resolution.awk,
# and solve_structure_lite. Order: $XDS_HOME, the autoxdsfiles subfolder beside
# this script, the directory of this script, and the original SSRL location.
if [ -z "$XDS_HOME" ]; then
    if [ -e "${SCRIPT_DIR}/autoxdsfiles/find_img.pl" ]; then
        XDS_HOME="${SCRIPT_DIR}/autoxdsfiles"
    elif [ -e "${SCRIPT_DIR}/find_img.pl" ]; then
        XDS_HOME="$SCRIPT_DIR"
    else
        XDS_HOME="/home/sw/utils/autoxds"
    fi
fi

# Program that reads the image header. The SSRL getImgHeader is a Linux x86-64
# binary, so every other system (macOS included) uses getImgHeader.py instead.
# Order: $GETIMGHEADER, getImgHeader on the PATH, the SSRL binary in XDS_HOME
# (Linux x86-64 only), and getImgHeader.py in XDS_HOME.
if [ -z "$GETIMGHEADER" ]; then
    if command -v getImgHeader > /dev/null 2>&1; then
        GETIMGHEADER="getImgHeader"
    elif [ "$(uname -s)" == "Linux" ] && [ "$(uname -m)" == "x86_64" ] && [ -x "${XDS_HOME}/getImgHeader" ]; then
        GETIMGHEADER="${XDS_HOME}/getImgHeader"
    else
        GETIMGHEADER="${XDS_HOME}/getImgHeader.py"
    fi
fi

options="-last -symm -cell -highres -lowres -friedel -merge -wait -help"
if [ $# -eq 0 ]; then

    echo " "
    echo " ERROR: image name not specified, exiting. "
    echo " "
    echo " Usage:" "${0}" " imagename [options] "
    echo " The options are: $options"
    echo " For more information, type " "${0}" " -help "
    echo " "

    exit
fi

## The following parses the input, prints the help and does a primitive sanity check


#defaults

arguments=()
friedel="TRUE"
merge="TRUE"
full=0
lowres=40
highres=0
sgnumber=0
sym="SPACE_GROUP_NUMBER= $sgnumber"
cell=()
unitcell=""
isigma=""
copysg=""
anom=""
scale=aimless
waitmessage=""
waitsec=""
phasing=""
endimage=""
lastdiskimage=""

args=("$@")
nargs=$#
num=0
while [ "$num" -lt "$nargs" ]; do
    arg="${args[$num]}"
    numm=$((num + 1))
    next="${args[$numm]}"

    if [ "$arg" == "-help" ]; then
        echo
        echo "${0} must be provided at least with the first image name in the data set (preceded by the directory path)"
        echo "Optional input: "
        echo "-last    followed by last image to be processed. Defaults to last image in directory"
        echo "-full    Reprocesses the data using the refined parameters from the CORRECT step"
        echo "-symm    followed by space group *number*. NOTE: This option is only used if the unit cell is supplied"
        echo "         If the cell is given, the space group will be used for indexing and integration. The space "
        echo "         group will *not* be changed by POINTLESS"
        echo "-cell    followed by a b c alpha beta gamma"
        echo "-highres followed by high resolution limit. Defaults to no limit"
        echo "-lowres  followed by low resolution limit. Defaults to  40 A"
        echo "-isigma  followed by I/SigmaI cutoff (applied after a first round of scaling)."
        echo "-friedel followed by  true (default) or false (for anomalous data)."
        echo "-merge   followed by true (default) or false (output unmerged reflections). NOTE: this"
        echo "         option only has an effect if you use the XDSCONV script to transform to SHELX/CNS format"
        #echo "-scala   uses SCALA for scaling and merging reflections instead of AIMLESS, which is the default since Sep 2013"
        echo "-wait    followed by the number of seconds to wait for the next image in the data set. Defaults to the exposure time plus 10 seconds"
        echo
        exit
    fi

    if [ "$arg" == "-last" ]; then
        # Drop leading zeros so that 0090 is read as 90
        endimage=$(echo "$next" | sed 's/^0*\([0-9]\)/\1/')
        arguments+=(-last "$endimage")
        if [[ -z "$endimage" || "$endimage" == [a-z]* ]]; then
            echo "Last image must be a number"
            exit
        fi
    fi
    if [ "$arg" == "-symm" ]; then
        sgnumber="$next"
        sym="SPACE_GROUP_NUMBER= $sgnumber"
        copysg="-c"
        if [[ -z "$sgnumber" || "$sgnumber" == [a-z]* ]]; then
            echo "Space group must be a number"
            exit
        fi
    fi
    if [ "$arg" == "-cell" ]; then
        cellparams=1
        cell=()
        while [ "$cellparams" -lt 7 ]; do
            value="${args[$((num + cellparams))]}"
            if [[ -z "$value" || "$value" == [a-z]* ]]; then
                echo "Cell parameter $cellparams must be a number"
                exit
            fi
            cell+=("$value")
            cellparams=$((cellparams + 1))
        done
        unitcell="UNIT_CELL_CONSTANTS= ${cell[*]}"
    fi
    if [ "$arg" == "-highres" ]; then
        highres="$next"
        arguments+=(-highres "$highres")
        if [[ -z "$highres" || "$highres" == [a-z]* ]]; then
            echo "Resolution must be a number"
            exit
        fi
    fi
    if [ "$arg" == "-lowres" ]; then
        lowres="$next"
        arguments+=(-lowres "$lowres")
        if [[ -z "$lowres" || "$lowres" == [a-z]* ]]; then
            echo "Resolution must be a number"
            exit
        fi
    fi
    if [ "$arg" == "-isigma" ]; then
        isigma="$next"
        if [[ -z "$isigma" || "$isigma" == [a-z]* ]]; then
            echo "I/SigmaI must be a number"
            exit
        fi
    fi
    if [ "$arg" == "-friedel" ]; then
        if [[ "$next" == [Ff][Aa][Ll][Ss][Ee] ]]; then
            friedel=FALSE
            anom="anomalous on"
        fi
    fi
    if [ "$arg" == "-merge" ]; then
        if [[ "$next" == [Ff][Aa][Ll][Ss][Ee] ]]; then
            merge=FALSE
        fi
    fi
    if [ "$arg" == "-full" ]; then
        arguments+=(-full)
        full=1
    fi
    if [ "$arg" == "-scala" ]; then
        scale=scala
    fi
    if [ "$arg" == "-wait" ]; then
        if [ "$numm" -ge "$nargs" ]; then
            waitsec=10
        else
            waitsec="$next"
            # The next argument is another option, so no wait time was given
            if [[ "$next" == -?[a-z]* ]]; then
                waitsec=10
            fi
        fi
        arguments+=(-wait)
        echo "XDS will wait for missing images. It will only use one job"
        echo
    fi
    if [[ "$arg" == -[sm]ad ]]; then
        phasing="${arg#-}"
    fi

    num=$((num + 1))

done

# Check that the helper programs are present before any directory is touched
missing=""
command -v "$GETIMGHEADER" > /dev/null 2>&1 || missing="$missing $GETIMGHEADER"
command -v bc > /dev/null 2>&1 || missing="$missing bc"
[ -e "${XDS_HOME}/find_img.pl" ] || missing="$missing ${XDS_HOME}/find_img.pl"
[ -e "${XDS_HOME}/calc_origin.pl" ] || missing="$missing ${XDS_HOME}/calc_origin.pl"
if [ -n "$isigma" ]; then
    [ -e "${XDS_HOME}/get_resolution.awk" ] || missing="$missing ${XDS_HOME}/get_resolution.awk"
fi
if [ -n "$phasing" ]; then
    [ -e "${XDS_HOME}/solve_structure_lite" ] || missing="$missing ${XDS_HOME}/solve_structure_lite"
fi
if [ -n "$missing" ]; then
    echo "ERROR: the following helper programs needed by ${0} cannot be found:"
    for item in $missing; do
        echo "   $item"
    done
    echo "Set XDS_HOME to the directory that holds the helper scripts."
    exit 1
fi

echo " "
date
#echo "This script is under development."
#echo "Please provide feedback to Ana (ana@slac.stanford.edu)"
#echo "For more information, see http://smb.slac.stanford.edu/public/facilities/software/xds "
echo " "

#Extract information from the image name

if [ ! -e "$1" ]; then
    echo "Image $1 does not exist"
    exit 1
fi

# The processing runs one directory down, so a relative path gains a leading ../
if [[ "$1" == /* ]]; then
    imagepath="$1"
else
    imagepath="../$1"
fi

#This is the image root name that will be used to build the template input to XDS. For h5 images we remove the "_data" string
imagefile="${imagepath##*/}"
imageroot=$(echo "${imagefile%.*}" | sed -E 's/(_data)?_[[:digit:]]+$//')
imagedir=$(dirname "$imagepath")

#If the input is a h5 master file, remove the trailing "_master" and build the full h5 image name
if [[ "$imagepath" == *_master.h5* ]]; then
    imageroot=$(echo "$imageroot" | sed 's/_master//')
    echo "It looks like a master h5 file was given as input"
    echo "XDS will assume that the first image file is ${imageroot}_data_000001.h5"
    echo
    imagepath="${imagedir}/${imageroot}_data_000001.h5"
    imagefile="${imagepath##*/}"
fi

if [[ "$imagefile" == *.* ]]; then
    extension="${imagefile##*.}"
else
    extension=""
fi

#Image is the file we will use to extract header information; for h5 this is the "master" file
image="$imagepath"
if [ "$extension" == "h5" ]; then
    image="${imagedir}/${imageroot}_master.${extension}"
fi
full_nr=$(echo "${imagefile%.*}" | grep -Eo '[[:digit:]]+$')
startimage=$(echo "$full_nr" | sed "s/^0*//")
templateext=$(echo "$full_nr" | sed 's/[0-9]/?/g')

#This is the input to XDS:
imagetemplate="${imagedir}/${imageroot}_${templateext}.${extension}"

workdir="${imageroot}_xds"
# Preserve the older processing results, just in case it is useful for comparison
if [ -d "$workdir" ]; then
    if [ -d "${imageroot}_xds_old" ]; then
        /bin/rm -fr "${imageroot}_xds_old"
    fi
    mv "${imageroot}_xds" "${imageroot}_xds_old"
    echo "Moving existing ${imageroot}_xds to ${imageroot}_xds_old"
    echo
fi
echo "Creating directory $workdir"
echo
mkdir "$workdir"

cd "$workdir" || exit 1

# Read the image header once and reuse it for every header item below
header=$("$GETIMGHEADER" "$image")

# hdr PATTERN COLUMN: print the given column of the header lines that match PATTERN
hdr () {
    printf '%s\n' "$header" | grep -- "$1" | awk -v col="$2" '{print $col}' | tr '\n' ' ' | sed 's/ *$//'
}

# For h5 data, the number of images comes from the master file
if [ "$extension" == "h5" ]; then
    if [ -z "$endimage" ]; then
        endimage=$(hdr NUMBER_OF_IMAGES 2)
    fi
    lastdiskimage="$endimage"
fi

#get latest image in image directory, make it last image to process if last image not provided
if [ -z "$lastdiskimage" ]; then
    newest=$(find "$imagedir" -maxdepth 1 -name "${imageroot}*_[0-9]*.${extension}" | sort -r | head -n 1)
    lastdiskimage=$(echo "${newest%.*}" | sed 's/^.*_0*//g')
fi
if [ -z "$endimage" ]; then
    endimage="$lastdiskimage"
fi
#Do not use the most image written to disk if it is more recent than the last image
if [ "$lastdiskimage" -gt "$endimage" ]; then
    lastdiskimage="$endimage"
fi


# check images

if [ "$endimage" -eq "$startimage" ]; then
    echo "More than two images are required for autoindexing"
    exit
fi

startimage2="$startimage"
if [ "$endimage" -lt "$startimage" ]; then
    startimage="$endimage"
    endimage="$startimage2"
fi

echo "Input: Image template= $imagetemplate, startimage= $startimage, endimage=$endimage"

echo

# check for unit cell
getindex=0

if [ -n "$unitcell" ] && [ "$sgnumber" == "0" ]; then
    sym="SPACE_GROUP_NUMBER= 1"
    echo
    echo "Warning: No space group number given. P1 will be used to integrate the data."
    echo
    #unitcell=""
fi

if [ -z "$unitcell" ] && [ "$sgnumber" != "0" ]; then
    echo
    echo "Warning: The unit cell was not supplied. The space group $sgnumber will be only used for scaling with XSCALE."
    copysg=""
    sym="SPACE_GROUP_NUMBER= 0"
fi

if [ -n "$unitcell" ] && [ "$sgnumber" != "0" ]; then
    getindex=1
fi

#echo $unitcell

format=""
#if [ "$extension" == "mccd" ]; then
#    format="DIRECT TIFF"
#fi

#
#
# Make the XDS input file
#
#Extract information from header:

#echo $image
NX=$(hdr SIZE2 2)
NY=$(hdr SIZE1 2)

# beam center
beam_x=$(hdr BEAM_CENTER_X 2)
beam_y=$(hdr BEAM_CENTER_Y 2)
header_convention=$(hdr HEADER_CONVENTION 2)

# pixel size
QX=$(hdr PIXEL_SIZE 2)
QY=$(hdr PIXEL_SIZE 2)

#Other
dist=$(hdr DISTANCE 2)
range=$(hdr OSC_RANGE 2)
phistart=$(hdr OSC_START 2)
wave=$(hdr WAVELENGTH 2)
overload_cutoff=$(printf '%s\n' "$header" | grep OVERLOAD_CUTOFF | awk '{printf "%d",$2}')
detectortype=$(hdr "DETECTOR " 2)
exptime=$(hdr "EXPOSURE " 3)
if [ "$waitsec" == "10" ]; then
    waitsec=$(echo "$waitsec +$exptime" | bc)
fi
if [ -n "$waitsec" ]; then
    waitmessage="SECONDS= $waitsec"
    echo "XDS will wait for new images for $waitsec seconds"
    echo
fi

#echo "Detector is $detectortype"
#Locate the images number needed for spot searching for autoindexing
#We want three ranges, of 5 degrees each if possible

endphi=$(echo "$phistart + 10" | bc)

spotendimage1=$("${XDS_HOME}/find_img.pl" -startimg "$startimage" -osc "$range" -startphi "$phistart" -endphi "$endphi")
diff=$(echo "$spotendimage1 - $startimage" | bc)

endphi=$(echo "$phistart + 90" | bc)
spotendimage3=$("${XDS_HOME}/find_img.pl" -startimg "$startimage" -osc "$range" -startphi "$phistart" -endphi "$endphi")
#echo $spotendimage3 $endimage
if [ "$spotendimage3" -gt "$lastdiskimage" ]; then
    spotendimage3="$lastdiskimage"
fi
spotstartimage3=$(echo "$spotendimage3" "$diff" | awk '{print $1 - $2}')

spotstartimage2=$(echo "($spotstartimage3 + $spotendimage1)/2 - $diff/2" | bc)
spotendimage2=$(echo "$spotstartimage2" "$diff" | awk '{print $1 + $2}')

#
echo > XDS.INP

echo "! " >> XDS.INP
echo "! Job definition parameters" >> XDS.INP
echo "! " >> XDS.INP
echo "NAME_TEMPLATE_OF_DATA_FRAMES= $imagetemplate $format" >> XDS.INP
echo "DATA_RANGE= $startimage $endimage" >> XDS.INP

diff=$(echo "$endimage - $startimage" | bc)


if [ "$spotstartimage2" -lt "$spotendimage1" ]; then
    echo "SPOT_RANGE= $startimage $lastdiskimage ">> XDS.INP
    echo "Image range used for autoindexing:"
    echo "$startimage" "$lastdiskimage"
    echo
else
    echo "SPOT_RANGE= $startimage $spotendimage1" >> XDS.INP
    echo "SPOT_RANGE= $spotstartimage2 $spotendimage2" >> XDS.INP
    echo "SPOT_RANGE= $spotstartimage3 $spotendimage3" >> XDS.INP
    echo "Image ranges used for autoindexing:"
    echo "$startimage" "$spotendimage1"
    echo "$spotstartimage2" "$spotendimage2"
    echo "$spotstartimage3" "$spotendimage3"
    echo
fi

#Number of processors in the machine (Linux first, then macOS)
if [ -r /proc/cpuinfo ]; then
    nproc=$(grep -c processor /proc/cpuinfo)
else
    nproc=$(sysctl -n hw.ncpu 2> /dev/null)
fi
if [ -z "$nproc" ]; then
    nproc=8
fi
mnproc=$(echo "$nproc/8" | bc)
# A machine with fewer than 8 cores would otherwise ask XDS for 0 processors
if [ "$mnproc" -lt 1 ]; then
    mnproc=1
fi

echo "JOB= XYCORR INIT COLSPOT IDXREF " >> XDS.INP
echo "MAXIMUM_NUMBER_OF_PROCESSORS= $mnproc " >> XDS.INP
echo "MAXIMUM_NUMBER_OF_JOBS= 8 " >> XDS.INP

#
# detector parameters
#
echo "! " >> XDS.INP
echo "! Detector parameters" >> XDS.INP
echo "! " >> XDS.INP
echo "DIRECTION_OF_DETECTOR_X-AXIS= 1.0 0.0 0.0" >> XDS.INP
echo "DIRECTION_OF_DETECTOR_Y-AXIS= 0.0 1.0 0.0" >> XDS.INP
#Use all pixels to the corners
echo "TRUSTED_REGION=0.0 1.41"  >> XDS.INP

#Should use detectorype for all of these

if [ "$detectortype" == "ADSC" ]; then
    echo "DETECTOR=ADSC MINIMUM_VALID_PIXEL_VALUE=1 OVERLOAD=$overload_cutoff" >> XDS.INP
elif [ "$detectortype" == "MARCCD325" ]; then
    echo "DETECTOR=MARCCD MINIMUM_VALID_PIXEL_VALUE=1 OVERLOAD=$overload_cutoff" >> XDS.INP
elif [ "$extension" == "cbf" ] || [ "$extension" == "h5" ]; then
    echo "MINIMUM_NUMBER_OF_PIXELS_IN_A_SPOT=3 " >> XDS.INP
    echo "NUMBER_OF_PROFILE_GRID_POINTS_ALONG_ALPHA/BETA=13" >> XDS.INP
    echo "NUMBER_OF_PROFILE_GRID_POINTS_ALONG_GAMMA=13  " >> XDS.INP
    if [ "$detectortype" == "PILATUS" ]; then
        echo "DETECTOR=PILATUS MINIMUM_VALID_PIXEL_VALUE=0 OVERLOAD=$overload_cutoff " >> XDS.INP
        echo "SENSOR_THICKNESS=0.32" >> XDS.INP
    elif [ "$detectortype" == "Dectris" ]; then
        if [ "$extension" == "h5" ]; then
            if [ ! -e "$XDS_H5_PLUGIN" ]; then
                echo "Warning: the HDF5 plugin $XDS_H5_PLUGIN does not exist. Set XDS_H5_PLUGIN to your durin or neggia plugin."
                echo
            fi
            echo  "LIB= $XDS_H5_PLUGIN" >> XDS.INP
        fi
        echo "DETECTOR=EIGER MINIMUM_VALID_PIXEL_VALUE=0 OVERLOAD=$overload_cutoff " >> XDS.INP
        echo "SENSOR_THICKNESS=0.45" >> XDS.INP
    fi
fi

#
# detector paramters from the image header
#

# print relevant information
echo "NX= $NX NY= $NY QX= $QX QY= $QY" >> XDS.INP

# for debugging
# echo "beam center x = $beam_x beam center y = $beam_y"

# calculate origin
# generates values that have more significant digits than the previous version

if [ "$header_convention" != "SSRL_2.0" ]; then
    header_convention="$detectortype"
fi

ORGX=$("${XDS_HOME}/calc_origin.pl" "$header_convention" x "$NX" "$beam_x" "$QX")
ORGY=$("${XDS_HOME}/calc_origin.pl" "$header_convention" y "$NY" "$beam_y" "$QY")

echo "ORGX= $ORGX ORGY= $ORGY" >> XDS.INP

# experimental parameters
echo "!" >> XDS.INP
echo "! Experiment parameters" >> XDS.INP
echo "!" >> XDS.INP

# experimental parameters from image header


echo "DETECTOR_DISTANCE= $dist" >> XDS.INP
echo "OSCILLATION_RANGE= $range" >> XDS.INP
echo "X-RAY_WAVELENGTH= $wave" >> XDS.INP
echo "ROTATION_AXIS= 1.0  0.0 0.0" >> XDS.INP
echo "INCIDENT_BEAM_DIRECTION=0.0 0.0 1.0" >> XDS.INP


###### The polarization should be beamline dependent. Put in the todo list...
######
echo "FRACTION_OF_POLARIZATION=0.9" >> XDS.INP
echo "POLARIZATION_PLANE_NORMAL= 0.0 1.0 0.0" >> XDS.INP
######

# Air should be corrected based on energy, needs to investigate. Put in the todo list: ok
# When comment out AIR, XDS calculates the proper fraction of intensity loss by air absorption
echo "! AIR=0.001 " >> XDS.INP
echo "! " >> XDS.INP
echo "! Crystal parameters" >> XDS.INP
echo "! " >> XDS.INP
echo "INCLUDE_RESOLUTION_RANGE= $lowres $highres" >> XDS.INP
echo "$sym" >> XDS.INP
echo "FRIEDEL'S_LAW= $friedel" >> XDS.INP
echo "$unitcell" >> XDS.INP
echo "$waitmessage" >> XDS.INP
#

### Make the XSCALE input file

echo > XSCALE.INP

echo "! " >> XSCALE.INP
echo "! Scaling parameters" >> XSCALE.INP
echo "! " >> XSCALE.INP
echo "OUTPUT_FILE= XDS_SCALE.HKL" >> XSCALE.INP
echo "INPUT_FILE= XDS_ASCII.HKL" >> XSCALE.INP
echo "! Uncomment the following keyword if you want to apply dose correction to individual reflections." >> XSCALE.INP
echo "! Beware: this does not always work. See http://strucbio.biologie.uni-konstanz.de/xdswiki/index.php/XSCALE#for_individual_reflections" >> XSCALE.INP
echo "! CRYSTAL_NAME= ${imageroot}" >> XSCALE.INP
echo "MERGE= $merge"  >> XSCALE.INP
echo "FRIEDEL'S_LAW= $friedel" >> XSCALE.INP
echo "MAXIMUM_NUMBER_OF_PROCESSORS= 8 " >> XSCALE.INP


### Make the XDSCONV input file

echo > XDSCONV.INP

echo "! " >> XDSCONV.INP
echo "! Output file format conversion" >> XDSCONV.INP
echo "! " >> XDSCONV.INP
echo "OUTPUT_FILE= XDS_CONV.HKL SHELX" >> XDSCONV.INP
echo "! OUTPUT_FILE= XDS_CONV.HKL CNS" >> XDSCONV.INP
echo "INPUT_FILE= XDS_SCALE.HKL" >> XDSCONV.INP
echo "GENERATE_FRACTION_OF_TEST_REFLECTIONS= 0.05" >> XDSCONV.INP
echo "WILSON_STATISTICS= TRUE" >>  XDSCONV.INP
echo "FRIEDEL'S_LAW= $friedel" >> XDSCONV.INP


# Run XDS
#
#
echo Running "$XDS_PATH"
echo "Input files and results will be stored in the $workdir directory"
echo "See the file $workdir/$workdir.log to find out the job status"
echo "Detailed integration and postrefinement results can be found in INTEGRATE.LP and CORRECT.LP"
echo
echo "Autoindexing..."
xds_par > "$workdir.log"

#Was there an error in the autoindexing?
if [ ! -e XPARM.XDS ]; then
    echo
    echo "Autoindex failed catastrophically. See $workdir/IDXREF.LP. Integration cannot proceed!"
    echo "If you know the symmetry and unit cell, try providing it in the command line."
    echo "You can also edit $workdir/XDS.INP and use different options for autoindexing:"
    echo "See http://smb.slac.stanford.edu/facilities/software/xds or http://strucbio.biologie.uni-konstanz.de/xdswiki/"
    echo
    exit
fi

# last_error FILE: print the first three words of the last line that contains ERROR
last_error () {
    grep ERROR "$1" 2> /dev/null | awk '{line = $1" "$2" "$3} END {print line}'
}

badword='!!! ERROR !!!'
test=$(last_error IDXREF.LP)
if [ "$test" == "$badword" ]; then
    echo
    echo "Autoindex failed. See $workdir/IDXREF.LP. "
    echo "Will try integration anyway"
else
    echo "Autoindexing done. See $workdir/IDXREF.LP"
fi

cp XDS.INP XDS_INDEX.INP

#Do the rest of the jobs afterintegrating
# (a temporary file is used because sed -i differs between GNU and BSD sed)
sed -e "s/^JOB=.*/JOB= DEFPIX INTEGRATE CORRECT/" XDS.INP > XDS.INP.tmp && mv XDS.INP.tmp XDS.INP
echo
echo "Starting full integration..."
xds_par >> "$workdir.log"

#Was there an error in the integration?
test=$(last_error CORRECT.LP)
if [ "$test" == "$badword" ]; then
    echo
    echo "Integration failed. See $workdir/CORRECT.LP"
    exit
fi

if [ "$full" == "1" ]; then
    cp GXPARM.XDS XPARM.XDS
    cp GX-CORRECTIONS.cbf X-CORRECTIONS.cbf
    cp GY-CORRECTIONS.cbf Y-CORRECTIONS.cbf
    echo
    echo "Reintegrating data set using refined parameters..."
    xds_par >> "$workdir.log"
fi

echo "XDS has finished. See file: $workdir/CORRECT.LP."

if [ "$sgnumber" != "0" ]; then
    echo "SPACE_GROUP_NUMBER= $sgnumber" >> XSCALE.INP
    cellstring=$(grep "UNIT_CELL_CONSTANTS=" XDS_ASCII.HKL | awk '{print $2" "$3" "$4" "$5" "$6" "$7}')
#    echo
#    echo "The cell used for processing was $cellstring."
#    echo "If you choose a different lattice for scaling you will need to reindex the data and provide the unit cell."
#    echo
    echo "UNIT_CELL_CONSTANTS= $cellstring" >> XSCALE.INP
fi

echo
echo "Scaling the data with XSCALE"
xscale_par >> "$workdir.log"

#Was there an error in the scaling?
test=$(last_error XSCALE.LP)
if [ "$test" == "$badword" ]; then
    echo
    echo "Scaling failed. See $workdir/XSCALE.LP"
    exit
fi
echo "XSCALE has finished. See file: $workdir/XSCALE.LP"

echo "If you wish to run XDSCONV (to generate data for SHELX or CNS), edit $workdir/XDSCONV.INP "
echo " and run it by typing "\"xdsconv\" "in the $workdir directory"

#xdsconv >> $workdir.log

echo
echo "Transforming output to mtz with POINTLESS"
echo "pointless ${copysg} XDSIN INTEGRATE.HKL HKLOUT ${imageroot}_xds.mtz <<EOF > ${imageroot}_pointless.log" > pointless.com
echo "SETTING SYMMETRY-BASED" >> pointless.com
echo "END" >> pointless.com
echo "EOF" >> pointless.com

source ./pointless.com

if [ $? -eq 0 ]; then
    echo "POINTLESS finished. See $workdir/${imageroot}_pointless.log"
    echo
    echo "Scaling and merging data with ${scale}"
else
    echo
    echo "POINTLESS failed.See $workdir/${imageroot}_pointless.log".
    exit 1
fi

echo "$scale hklin ${imageroot}_xds.mtz hklout ${imageroot}_$scale.mtz ANOMPLOT ${imageroot}_$scale.anomplot \\" > "$scale.com"
echo "CORRELPLOT ${imageroot}_$scale.correlplot NORMPLOT ${imageroot}_$scale.normplot  \\">> "$scale.com"
echo "ROGUEPLOT ${imageroot}_$scale.rogueplot SCALES ${imageroot}_$scale.scales \\">> "$scale.com"
echo "ROGUES ${imageroot}_$scale.rogues <<EOF> ${imageroot}_$scale.log" >> "$scale.com"
echo "$anom" >> "$scale.com"
echo "END" >> "$scale.com"
echo "EOF" >> "$scale.com"

source "./$scale.com"

if [ $? -eq 0 ]; then
    echo "$scale finished. See $workdir/${imageroot}_$scale.log"
else
    echo "$scale failed. See $workdir/${imageroot}_$scale.log"
    exit 1
fi

RESOL=""

if [ -n "$isigma" ]; then
    resol=$(awk -v isigma="$isigma" -f "${XDS_HOME}/get_resolution.awk" "${imageroot}_$scale.log")

    if [ "$resol" != "0" ]; then
        RESOL="RESOL $resol"
        echo "Re-running scaling and merging data with $scale with resolution cutoff of $resol"
        echo
        echo "$scale hklin ${imageroot}_xds.mtz hklout ${imageroot}_$scale.mtz ANOMPLOT ${imageroot}_$scale.anomplot \\" > "${scale}_cut.com"
        echo "CORRELPLOT ${imageroot}_$scale.correlplot NORMPLOT ${imageroot}_$scale.normplot  \\">> "${scale}_cut.com"
        echo "ROGUEPLOT ${imageroot}_$scale.rogueplot SCALES ${imageroot}_$scale.scales \\">> "${scale}_cut.com"
        echo "ROGUES ${imageroot}_$scale.rogues <<EOF> ${imageroot}_${scale}_cut.log" >> "${scale}_cut.com"
        echo "$RESOL "  >> "${scale}_cut.com"
        echo "$anom " >>  "${scale}_cut.com"
        echo "END" >> "${scale}_cut.com"
        echo "EOF" >> "${scale}_cut.com"

        source "./${scale}_cut.com"
        echo "$scale finished. See $workdir/${imageroot}_${scale}_cut.log"
    fi
fi

echo
echo "Calculating structure factors with TRUNCATE"

echo "truncate hklin ${imageroot}_$scale.mtz hklout ${imageroot}_truncate.mtz <<EOF> ${imageroot}_truncate.log" > truncate.com
echo "$RESOL" >> truncate.com
echo "END" >> truncate.com
echo "EOF" >> truncate.com

source ./truncate.com

echo "TRUNCATE finished. See $workdir/${imageroot}_truncate.log"
echo
date
if [ -n "$phasing" ]; then

    #Input for structure solution
    read -r -a cell <<< "$(grep "Unit cell:" "${imageroot}_aimless.log" | awk '{print $3" "$4" "$5" "$6" "$7" "$8}' | tr '\n' ' ')"
    spag=$(grep "Space group:" "${imageroot}_aimless.log" | awk '{print $3 $4 $5 $6}')
    spagn=$(grep "Space group =" "${imageroot}_pointless.log" | awk -F "'" '{print $3}' | sed 's/[^0-9]//g')

    #Get out of the working directory
    cd ..

    if [ "$phasing" == "sad" ]; then
        "${XDS_HOME}/solve_structure_lite" "$workdir/${imageroot}_truncate.mtz" -cell "${cell[@]}" -symm $spag
        echo "Attempting structure solution: 	xds/solve_structure_lite $workdir/${imageroot}_truncate.mtz -cell ${cell[*]} -symm $spag"
    fi
    if [ "$phasing" == "mad" ]; then

        madfile=()
        madset=$(echo "$imageroot" | sed 's/_E[123]$//')
#       echo $madset
#       echo $imagedir
        imagedir=$(echo "$imagedir" | sed 's/^\.\././g')
#       echo ${imagedir}/${madset}_E1_${full_nr}.$extension

        for file in "${imagedir}/${madset}"_E*"_${full_nr}.${extension}"; do
            # Skip the unexpanded pattern when no file matches
            [ -e "$file" ] || continue
            echo "$file"
            madname="${file##*/}"
            madroot=$(echo "${madname%.*}" | sed -E 's/(_data)?_[[:digit:]]+$//')
            if [ ! -e "${madroot}_xds" ]; then
                echo
                echo "Processing data set $file with command: xds/autoxds $file ${arguments[*]} -cell ${cell[*]} -symm $spagn"
                echo
                "$SCRIPT_PATH" "$file" "${arguments[@]}" -cell "${cell[@]}" -symm $spagn
            fi
            madfile+=("${madroot}_xds/${madroot}_xds.mtz")
        done
        echo
        echo "Attempting structure solution:  xds/solve_structure_lite ${madfile[*]} -cell ${cell[*]} -symm $spag"
        "${XDS_HOME}/solve_structure_lite" "${madfile[@]}" -cell "${cell[@]}" -symm $spag
    fi
fi
