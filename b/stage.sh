#!/bin/sh
# stage.sh prev new: compile the compiler, the assembler pass, the
# preprocessor, the assembler and the library with the tools in
# directory prev; the results go to new.  Nothing but run10 is needed.
set -e
HERE=$(dirname "$(readlink -f "$0")")
R=$HERE/../run10
prev=$1 new=$2
mkdir -p $new
$R $prev/bp $HERE/bc.b $new/bc.b
$R $prev/bp $HERE/bp.b $new/bp.b
$R $prev/bp $HERE/as10.b $new/as10.b
cp $HERE/ba.b $HERE/printf.b $HERE/printn.b $HERE/core.b $new
for n in bc ba bp as10 printf printn core; do
	$R $prev/bc $new/$n.b $new/$n.i
	$R $prev/ba $new/$n.i $new/$n.s
done
for n in bc ba bp as10; do
	$R $prev/as10 $new/$n $HERE/brt.s $HERE/bi.s $new/$n.s $new/printf.s $new/printn.s
done
