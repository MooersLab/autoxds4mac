#!/usr/bin/perl 

# Yingssu Tsai
# 01-11-2010
# 01-12-2010
# 01-13-2010
# 01-14-2010

# OLD:
# input should be check_osc <image template> <first img> <last img>
# <image template> is in the format: imgpath_temp.ext where temp = certain number of "?"
# <first img> is a number
# <last img> is a number
# it is expected that the input values come from autoxds

# input is in the format of check_osc <begin> <mid> <end> <first img> <last img>
# <begin> is the beginning of the path and file name of the image file
# <mid> is the numerical code for the image file
# <end> is the extension at the end of the file
# <first img> is a number
# <last img> is a number
# it is expected that the input values come from autoxds

# exits when: the difference between OSC_START and the sum of the previous OSC_START + OSC_RANGE
#             is greater than 0.01
# exits when: the file does not exist and the image number is within the range of the first and last image
# exits when: getImgHeader does not return the values searched  

# debugging info
# print "#ARGV " . $#ARGV . "\n";

# obtain values from the command line 
# $template = $ARGV[0];
# $firstimg = $ARGV[1];
# $lastimg = $ARGV[2];
$tbegin = $ARGV[0];
$tmid = $ARGV[1];
$tend = $ARGV[2];
$firstimg = $ARGV[3];
$lastimg = $ARGV[4];

# debugging info
# print "template  " . $template . "\n";
# debugging info
# print "tbegin " . $tbegin . "\n";
# print "tmid " . $tmid . "\n";
# print "tend " . $tend . "\n";
# print "firstimg  " . $firstimg . "\n";
# print "lastimg  " . $lastimg . "\n";

# the first and last image numbers cannot be identical
if ($firstimg == $lastimg) {
   print "There is only one image. A comparison cannot be made.\n"; 
   exit;
} 

# the last image cannot have a smaller image number than the first image number
elsif ($lastimg < $firstimg) {
   print "The number for the last image is less than the number for the first image.\n";
   exit;
}
 
# determine the number of "?" in the file name
# get the string in the middle of "_" and "."
# $template =~ /\?(.*)\./;
# $imgtemp = $1;
# $imglength = length($imgtemp) + 1;
$imglength = length($tmid);

# debugging info
# print "imgtemp  " . $imgtemp . "\n";
# print "imglength " . $imglength . "\n";

# get the string in front of "_"
# $template =~ /(.*)_\?/;
# $filefront = $1;
$filefront = $tbegin;


# debugging info
# print "filefront " . $filefront . "\n";

# get the string behind ".";
# $template =~ /\?\.(.*)/;
# $fileend = $1;
$fileend = $tend;

# debugging info
# print "fileend " . $fileend . "\n"; 

# set up initial values
$prevstart = -1;
$prevrange = -1;

# go through each of the images, from the first image to the last image, incrementing by 1
for ($numfile = $firstimg; $numfile < $lastimg+1; $numfile = $numfile+1) {

#### set the string to make the image number
   $currnum = "";

#### the number of "?" will be substituted by numbers to create the entire file name
   $filelength = length($numfile);

# debugging info
# print "filelength " . $filelength . "\n";

#### find the difference between the raw image number and the number needed for the file name 
   $difflength = $imglength - $filelength;

# debugging info
# print "difflength " . $difflength . "\n"; 

#### error if the difference is less than 0
   if ($difflength < 0) {
     print "The image number is greater than allowed in the file name.\n";
     exit;
   }

#### variable for changing difference in characters for the image number 
   $tracklength = $difflength;

#### leading "0" for the image number 
   while ($tracklength != 0) {
      $currnum = $currnum . "0";
      $tracklength  = $tracklength - 1;
   }

# debugging info
# print "currnum " . $currnum . "\n";

#### set the file image number 
   $currnum = $currnum . $numfile;
#### set the current file name
   $currentfile = $filefront . "_" . $currnum . "." . $fileend; 
   $lastgoodimage = $numfile - 1;
 
# debugging info
# print "currentfile " . $currentfile . "\n";

#### getImgHeader <file> | grep OSC_START | awk '{print $2}'
   $startline = "getImgHeader " . $currentfile . " | grep OSC_START | awk '{print \$2}'";
   $startout = `$startline`;
   chomp($startout);
    
# debugging info
# print "startout " . $startout . "\n";

#### check if the file contains header information
   if ($startout eq "") {
      print "The file " . $currentfile . " does not contain image header information.\n";
      print $lastgoodimage;
      exit;
   }
 
#### getImgHeader <file> | grep OSC_RANGE | awk '{print $2}'
   $rangeline = "getImgHeader " . $currentfile . " | grep OSC_RANGE | awk '{print \$2}'";
   $rangeout = `$rangeline`;
   chomp($rangeout);

# debugging info
# print "rangeout " . $rangeout . "\n";

# debugging info
# print "prevstart " . $prevstart . "\n";
# print "prevrange " . $prevrange . "\n";

#### calculated the expected oscillation start for this image
#### get values from the previous start and range of oscillation
   $prevnum = $prevstart + $prevrange;

# debugging info
# print "prevnum " . $prevnum . "\n";

#### check for consecutive angles
#### instead of checking if $startout is equal to $prevnum
#### need to check if difference is greater than 0.01
#### otherwise the PILATUS data will always be notequal
   if (($startout - $prevnum > 0.01) && ($prevrange != -1) && ($prevstart != -1)) {
      print "There is a jump in the oscillation angle in " . $currentfile . "\n";
      print $lastgoodimage;
      exit;
   }

#### make the current values the previous values for the next cycle
   $prevstart = $startout;
   $prevrange = $rangeout;

}
print "ok";
