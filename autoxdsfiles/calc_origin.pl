#!/usr/bin/perl

# Yingssu Tsai
# 01-13-2010
# 01-14-2010

#Modified on 03/08/2016 by Ana Gonzalez
# input is calc_origin <detector> <x or y> <n> <beam_center> <q>
# the possible inputs for <detector> are "ADSC" "Dectris" (Eiger)" "MARCCD325"
# and "PILATUS" 
# it is expected that the input values come from autoxds

# debugging info
#print "#ARGV " . $#ARGV . "\n";

# obtaining values
$detect = $ARGV[0];
$coord = $ARGV[1];
$n = $ARGV[2];
$center = $ARGV[3];
$q = $ARGV[4];

# chomp($detect);
# chomp($coord);

# debugging info
# print "detector " . $detect . "\n";
# print "coordinate " . $coord . "\n";
# print "n (size) " . $n . "\n";
# print "center (beam_center) " . $center . "\n";
# print "q (pixel_size) " . $q . "\n";

# check detector type
#Since Oct 2017 the SSRL images using a new center convention have the 
#SSRL_2.0 tag in the header - Ana
if (($detect ne "MARCCD325") and ($detect ne "ADSC") and ($detect ne "PILATUS") and ($detect ne "Dectris") and ($detect ne "SSRL_2.0")) {
   print "The detector is not recognized.\n";
   exit; 
}

# check coordinate
if (($coord ne "x") and ($coord ne "y")) {
   print "The coordinate is not recognized.\n";
   exit;
}

# calculate origin based on dectector type
if (($detect eq "ADSC") and ($coord eq "x")) {
   $org = $center / $q;  
}
elsif (($detect eq "ADSC") and ($coord eq "y"))  {
   $org = $n - $center / $q;
}
elsif (($detect eq "PILATUS") and ($coord eq "y")) {
   $org = $n - $center / $q;
}
elsif (($detect eq "PILATUS") and ($coord eq "x")) {
   $org = $center / $q;
}
elsif (($detect eq "MARCCD325") and ($coord eq "y")) {
   $org = $n - $center / $q;
}
elsif (($detect eq "MARCCD325") and ($coord eq "x")) {
   $org = $center / $q;
}
elsif (($detect eq "Dectris") and ($coord eq "y")) {
   $org = $center / $q;
}
elsif (($detect eq "Dectris") and ($coord eq "x")) {
   $org = $center / $q;
}
elsif (($detect eq "SSRL_2.0") and ($coord eq "y")) {
   $org = $center / $q;
}
elsif (($detect eq "SSRL_2.0") and ($coord eq "x")) {
   $org = $center / $q;
}

print $org;
print "\n";
