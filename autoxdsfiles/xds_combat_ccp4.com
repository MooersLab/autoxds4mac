#!/bin/bash
combat HKLIN XDS_ASCII.HKL HKLOUT XDS_ASCII_scala.mtz << eof
scale 1.0
input XDSASCII
pname project
xname ssrl 
dname xds
eof
