#!/usr/local/bin/awk

BEGIN {
    min = 20.0
    bestsg = 0
    sg = 0
    symmetry ="SPACE_GROUP_NUMBER=0" 
}
/^ CHARACTER/ {
   getline
   for( i=1;i<44;i++) {
       getline 
	   if ($3 < min)  {
	       lattice = $2
	       if (lattice == "aP") {sg= 1; lengths = $4" "$5" "$6; angles = $7" "$8" "$9}
	       if (lattice == "mP") {sg= 3; lengths = $4" "$5" "$6; angles = "90 "$8" 90"}
	       if (lattice == "mC") {sg= 5; lengths = $4" "$5" "$6; angles = "90 "$8" 90"}
	       if (lattice == "iC") {sg= 5; lengths = $4" "$5" "$6; angles = "90 "$8" 90"}
	       if (lattice == "oP") {sg= 16; lengths = $4" "$5" "$6; angles = "90 90 90"}
	       if (lattice == "oC") {sg= 21; lengths = $4" "$5" "$6; angles = "90 90 90"}
	       if (lattice == "oF") {sg= 22; lengths = $4" "$5" "$6; angles = "90 90 90"}
	       if (lattice == "oI") {sg= 23; lengths = $4" "$5" "$6; angles = "90 90 90"}
	       if (lattice == "tP") {sg= 75; lengths = $4" "$4" "$6; angles = "90 90 90"}
	       if (lattice == "tI") {sg= 79; lengths = $4" "$4" "$6; angles = "90 90 90"}
	       if (lattice == "hP") {sg= 143; lengths = $4" "$4" "$6; angles = "90 90 120"}
	       if (lattice == "hR") {sg= 146; lengths = $4" "$4" "$6; angles = "90" "90" "120"}
	       if (lattice == "cP") {sg= 195; lengths = $4" "$4" "$4; angles = "90 90 90"}
	       if (lattice == "cF") {sg= 196; lengths = $4" "$4" "$4; angles = "90 90 90"}
	       if (lattice == "cI") {sg= 197; lengths = $4" "$4" "$4; angles = "90 90 90"}
 
	       if (sg > bestsg) {
		   bestsg = sg;
		   symmetry = "SPACE_GROUP_NUMBER=" bestsg
		   cell = "UNIT_CELL_CONSTANTS=" lengths" "angles;
		   idx = "REIDX= "$10" "$11" "$12" "$13" "$14" "$15" "$16" " $17" "$18" "$19" "$20" "$21;
	       }
	    }


   }
 
   print symmetry ;
    print cell;
    print idx;

}
    



