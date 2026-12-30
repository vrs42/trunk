#!/usr/bin/perl

$SVNURL="https://svn.so-much-stuff.com/svn/trunk/Verilog/DEC";
$EAGLE="$ENV{'HOME'}/Eagle/projects/DEC/Mxxx";

$head = <<'EOM';
<?php
  $title = "Verilog Stuff";
  include $_SERVER['DOCUMENT_ROOT'].'/pdp8/header.php';
?>
<BODY>
<TABLE>
<TR>
<TD vAlign=top>
    <P>Most of this page is about Verilog models of DEC's circuit boards.
    <P><B>For the CPU models, go <A href=cpu.php>here</A></B>.
    <P>Beware -- almost none of this
stuff has been fully debugged!  It's just here in case it is of some use
to someone.
    <P>I use Eagle CAD V6 software with the "Pro" license to develop schematics
and board drawings for replicas of DEC circuit boards.  The files pointed
to below are derived from these drawings.  The netlist/pinlist is extracted
from the schematic drawing with a Perl script.  Another Perl script translates
the portions which contain "logic" to equivalent CUPL code.  (The CUPL language
is close to the original TTL-style semantics.)  Yet another pair of Perl script
reads the CUPL, and emits equivalent Verilog.
    <P>The directories referenced thus contain CUPL and Verilog equivalents
to the bulk of the circuitry of the corresponding DEC board, in 1-1
correspondence with the original schematics.  (Barring of course schematic
transcription errors in the Eagle drawings or bugs in the Perl scripts.)
    <P>Components which do not correspond to logic -- pull-up resistors,
pulse transformers, linear ICs, etc. are not included, but the nets to which
these components connect are treated as connectors, and if they connect to
logic components, this will be reflected in the module interface.
    <P>The code presented here is extracted from the projects/DEC/Mxxx
directory, since that's where most of the boards which contain logic
reside.
    <P>If you enjoy reading Perl code, the relevant scripts live
<A href="https://svn.so-much-stuff.com/svn/trunk/Verilog/bin/">here</A>.
<DL>
<DT>
The boards processed:
</TR>
</TABLE>
EOM
print $head;

#
# Find a DESCRIPTION file, and extract the ddescription from it.
sub description {
  local($f) = @_;
  local($d) = "$EAGLE/$f"; $d =~ s/.$//;
  open(INPUT, "$d/DESCRIPTION") || die "$d/DESCRIPTION: $!";
  $dirs++;
  $lineone = '';
  $lineone = <INPUT>;
}

#
# Read a schematic and "export" the partlist and pinlist.
# Note that we don't try to properly parse the XML.
#
# Extract the information in a format similar to the Eable
# EXPORT PARTLIST and EXPORT PINLIST commands.
#
sub mycmp {
  $sa = $a; $sb = $b; # Copies to whittle on.
  while ($sa cmp "") {
    if ($sa =~ s/^(\d+)//) {
      $da = $1;
      if ($sb =~ s/^(\d+)//) {
        return $da <=> $1 if $da <=> $1;
        next; # Both numeric and equal
      }
      return $da cmp $sa if $da cmp $sa;
    }
    # Not numbers, check next character.
    undef $da, $db;
    $da = $1 if $sa =~ s/^(.)//;
    $db = $1 if $sb =~ s/^(.)//;
    return $da cmp $db if $da cmp $db;
  }
}

#
# Process a directory.
sub process {
  local($d) = @_;
  chdir($root) || die "$root: $!";
  chdir($d) || die "$d: $!";
  # Get a list of the subdirectories.
  opendir(DIR, '.') || die "$d: $!";
# sub byname { $a cmp $b }
  foreach $f (sort mycmp readdir(DIR)) {
    if (-d $f) {
      next if $f eq '.';
      next if $f eq '..';
      next if $f eq '.svn';
      # Mark directories to skip by imbedding a blank in the name.
      next if $f =~ / /;
      next if $f =~ /^no/;
      &description($f);
      $link = "$SVNURL/$f";
      print "<TR>\n<TD><b><a href=$link target=_blank>$f</a></b>\n<TD>$lineone</TR>\n";
      next;
    }
    # It's a regular file, ignore it.
  }
  closedir(DIR);
  chdir($root) || die "$root: $!";
}
#
# Walk the directory tree, looking for DESCRIPTION files.
print "<div style='overflow-y: auto; height:33vh;'>\n<TABLE>\n";
$root = `pwd`;
chop $root;
$f = '';
&process('.');
print "</TABLE></div>\n";

print STDERR "$dirs directories\n";

$tail = <<'EOM';
<?php include $_SERVER{'DOCUMENT_ROOT'}.'/pdp8/footer.php'; ?>
EOM
print $tail;
