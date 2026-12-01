# -v isigma=XXX
BEGIN {
  isigma = isigma;
  resol = 0;
}

{
if ($0 == " N 1/resol^2 Dmin(A) Rmrg  Rfull   Rcum  Ranom  Nanom    Av_I  SIGMA I/sigma   sd Mn(I/sd)  Nmeas  Nref  Ncent FRCBIAS  Nbias $$") {
  i = NR + 5;
  j = NR + 14;
} 
 
 while  (NR == i && NR <= j) {
	      if ( $13 >= isigma) {

	      res = $3; isig = $13;
               resol = 0;
	      
	      }
	      else {
 		fac1 = (isig - isigma)/(isigma - $13);
		fac2 = fac1 * $3;
		resol = (res + fac2)/(fac1 + 1.0);
		break;
     
	      }

i++

}

if ($0 == "  N  1/d^2    Dmid   Rmrg  Rfull   Rcum  Rmeas   Rpim    Nmeas      AvI  RMSdev    sd  I/RMS Mn(I/sd)  FrcBias  $$ $$" || $0 == "  N  1/d^2    Dmid   Rmrg  Rfull   Rcum  Rmeas   Rpim    Nmeas      AvI  RMSdev    sd  I/RMS Mn(I/sd)  FrcBias   $$ $$") {
  i = NR + 1;
}
while  ( NR == i) {
   if ($1 == "$$") {
     break;
   } else if ( $14 >= isigma) {

	      res = $3; isig = $14;
               resol = 0;
	      }
	      else {
 		fac1 = (isig - isigma)/(isigma - $14);
		fac2 = fac1 * $3;
		resol = (res + fac2)/(fac1 + 1.0);
		break;
     
	      }

 i++;
 }
}
	
END {print resol}
