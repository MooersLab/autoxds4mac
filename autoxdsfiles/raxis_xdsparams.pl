#!/usr/bin/perl -w

#1 	Device Name 	Character 	10 	
#2 	Version 	Character 	10 	
#3 	Crystal name 	Character 	20 	
#4 	Crystal system 	Character 	12 	
#5 	%Gâ%@iðj 	Real Number 	4 	
#6 	%Gââ%@iðj 	Real Number 	4 	
#7 	%GâÆ%@iðj 	Real Number 	4 	
#8 	%GÆ%@¿ 	Real Number 	4 	
#9 	%GÆ%@À 	Real Number 	4 	
#10 	%GÆ%@Á 	Real Number 	4 	
#11 	Space group 	Character 	12 	
#12 	Mosaic spread 	Real Number 	4 	
#13 	Memo 	Character 	80 	
#14 	Reserve 	Character 	84 	
#15 	Date 	Character 	12 	
#16 	Measure Person 	Character 	20 	
#17 	X-ray Target 	Character 	4 	
#18 	Wavelength 	Real Number 	4 	
#19 	Monochrometer @@ 	Character 	20 	
#20 	Monochrome%Gâ%@Q%GÆ%@Æi%Gâ¹%@j 	Real Number 	4 	
#21 	Collimeter 	Character 	20 	
#22 	%Gâ%@j%GÆ%@À Filter 	Character 	4 	
#23 	Camera Length (mm) 	Real Number 	4 	
#24 	X-ray Pipe Volgage@ 	Real Number 	4 	
#25 	X-ray Pipe Electric Current 	Real Number 	4 	
#26 	X-ray Focus 	Character 	12 	
#27 	X-ray Optics 	Character 	80 	
#28 	Camera Shape 	Integer 	4 	0:flat
#29 	Weissenberg Oscillation 	Real Number 	4 	
#30 	Reserve 	Character 	56 	
#31 	Mount Axis 	Character 	4 	}reciprocal lattice axis
#32 	Beam Axis 	Character 	4 	}lattice axis
#33 	%GÆ%@Ó0 	Real Number 	4 	
#34 	%GÆ%@Ó Start 	Real Number 	4 	
#35 	%GÆ%@Ó End 	Real Number 	4 	
#36 	Times of Oscillation 	Integer 	4 	
#37 	Exposure Time (minutes) 	Real Number 	4 	
#38 	Direct Beam Position (x) 	Real Number 	4 	
#39 	Direct Beam Position (y) 	Real Number 	4 	
#40 	%GÆ%@Öi%GÆ%@Æj 	Real Number 	4 	
#41 	%GÆ%@Ô 	Real Number 	4 	
#42 	%Gâ%@Q%GÆ%@Æ 	Real Number 	4 	
#43 	%GÆ%@Ê 	Real Number 	4 	
#44 	Reserve 	Character 	180 	
#45 	x Direction Pixel Number 	Integer 	4 	
#46 	y Direction Pixel Number 	Integer 	4 	
#47 	x Direction Pixel Size (mm) 	Real Number 	4 	
#48 	y Direction Pixel Size (mm) 	Real Number 	4 	
#49 	Record Length (Byte) 	Integer 	4 	
#50 	Number of Record 	Integer 	4 	
#51 	Read Start Line 	Integer 	4 	
#52 	IP Number 	Integer 	4 	
#53 	Output Ratio (High/Low) 	Real Number 	4 	
#54 	Fading Time 1 	Real Number 	4 	Time to exposure completion to Read Start
#55 	Fading Time 2 	Real Number 	4 	Time to exposure completion to Read End
#56 	Host Computer Classification	Character 	10 	
#57 	IP Classification 	Character 	10 	
#58 	Data Direction (horizontal direction) 	Integer 	4 	0: From Left to Right, 1: From Right to Left
#59 	Data Direction (vertical direction) 	Integer 	4 	0: From Down to Up,1: Up to Down
#60 	Data Direction (front and back) 	Integer 	4 	0:Front1:Back
#61 	Reserve 	Character 	10 	

die "ERROR: Missing Argument. \nUsage: $0 [options] <image_filename>\n" unless @ARGV;

while ($_ = $ARGV[0], /^-/) {
        shift;
        last if /^--$/;
        # if (/^-D(.*)/) { $debug = $1 }
        if (/^-v/)     { $verbose = 1 }
        # ...           # other switches
}

open ( FILE, '<', $ARGV[0] ) or
        die ( "ERROR: Cannot open file" );

read ( FILE, $devname, 10);
read ( FILE, $version, 10);
seek (FILE , 40+12+24+12+4+80+84, 0);
read ( FILE, $date, 12);
read ( FILE, $person, 20);
read ( FILE, $target, 4);
read (FILE, $wavebigendian, 4);
seek (FILE , 520+4, 0);
read ( FILE, $phistartbigendian, 4);
read ( FILE, $phiendbigendian, 4);
read ( FILE, $timesoscbigendian, 4);
read ( FILE, $exposureminutesbigendian, 4);
read ( FILE, $beamxbigendian, 4);
read ( FILE, $beamybigendian, 4);

close(FILE);

$wavelittleendian = reverse $wavebigendian;
$phistartlittleendian = reverse $phistartbigendian;
$phiendlittleendian = reverse $phiendbigendian;
$timesosclittleendian = reverse $timesoscbigendian;
$exposureminuteslittleendian = reverse $exposureminutesbigendian;
$beamxlittleendian = reverse $beamxbigendian;
$beamylittleendian = reverse $beamybigendian;


$wave = unpack ('f*', $wavelittleendian) ;
$phistart = unpack ('f*' ,$phistartlittleendian );
$phiend = unpack ('f*' , $phiendlittleendian);
$exposures = unpack  ('i*' , $timesosclittleendian);
$exposureminutes = unpack ('f*' ,$exposureminuteslittleendian);
$exposureseconds = $exposureminutes * 60 ;
$beamx = unpack ('f*' ,$beamxlittleendian);
$beamy = unpack ('f*' ,$beamylittleendian);
$osc = $phiend - $phistart;

if ($verbose) {
    print "ORGX= ${beamx}  ORGY= ${beamy} \n";
    print "OSCILLATION_RANGE= ${osc} \n";
    print "X-RAY_WAVELENGTH= ${wave} \n";

} else {
    print "$devname \n";
    print "$version \n";
    print "$date \n";
    print "$person \n";
    print "$target \n";
    printf "%f\n", $wave ;
    printf "%f\n",$osc;
    printf "%f\n",$phistart;
    printf "%f\n",$phiend;
    printf "%d\n",$exposures;
    printf "%f\n",$exposureseconds ;
    printf "%f\n",$beamx ;
    printf "%f\n",$beamy;
}


exit
