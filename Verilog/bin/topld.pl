#!/usr/bin/perl

# Perl script to read the partlist and pinlist from Eagle and 
# output CUPL to instantiate the parts.

# Parts left external:
#   The 8t13 and 8t14 are line drivers and receivers.
#   The DEC4011 is a transistor array.
#   7545x are higher power drivers than can be emulated in the CPLD.
#   The 1808 is a 1013-style UART.
#   The f3341 FIFO is a memory too large for the CPLD.
#   The 9601 is a monostable.
#   The dec2501 is a diode clamp array.
#   The 7413 has hysteresis, which is not a logic function.
#   The 7481 is a 16 bit RAM.
#   The 7489 is a 64 bit RAM.
#   The 7412x are monostables.
#   The 74221 are monostables.
#   The 74287 ROM is a memory too large for the CPLD.
#   The 74288 ROM is a memory too large for the CPLD.
#   The mc1439 is an op amp.
#   The mc1709 is an op amp.

#
# Edit History:
# 12/15/2026
#   See CHANGES.md for the details of this set of fixes.
#   Errors in a template are now reported, not silently discarded.
#   An input that isn't connected reads as 'b'1.
#   Equations for outputs that aren't connected are omitted.
#   The last part in the pinlist is no longer ignored if there isn't
#   a blank line after it.
#   Different Eagle names that map to the same CUPL name are kept separate.
#   Tri-state outputs on the same signal are merged.
#   Signals with more than one driver are reported.
#
# Known bugs:
#  Signal names are sometimes generated to provide access to
#  values on pins that weren't explicitly used in the Eagle
#  model.  Things will currently fail if there are more than 
#  32 of these.
#
#  OC outputs are not the only signals with high impedance states.
#  A facility is needed to accumulate .oe information for tri-state
#  outputs, and merge them appropriately at the end.  The OC assign
#  routine can then be recoded to use it, and direct assignments to
#  <foo>.oe can be recoded.
#
$edebug = 0;
sub term {
  local($indent) = @_;
  local($term);
  # The term is an identifier or a parenthesised expression.
  if ($rh =~ s/^\s*[(]//) {
    $term = &expression("$indent ");
warn "term: expression returned: ($term)\n" if $edebug;
    # If it's a single thing (or its inverse), skip the parentheses.
    if ($term =~ /[!&\$#]/ && $term !~ /^!*(\w+|([(]([^()]++|(?2))*[)]))$/) {
      $term = "($term)";
    }
    $rh =~ s/^[)]//;
  } else {
    if ($rh =~ s/^\s*([^!&#\$)\s;]+)\s*//) {
      $term = $1;
    } else {
      # An input that isn't connected to anything.  TTL reads that as high.
      $term = "'b'1";
    }
  }
  return $term;
}

sub nterm {
  local($indent) = @_;
  # The nterm is a term or a negated nterm.
  if ($rh =~ s/^\s*[!]\s*//) {
    local($nterm) = "!" . &nterm("$indent ");
    $nterm =~ s/^!!//;
    $nterm =~ s/^!'b'0\b/'b'1/;
    $nterm =~ s/^!'b'1\b/'b'0/;
    return $nterm;
  } else {
    return &term($indent);
 }
}

# Combine the operands of an AND or an OR.  $null is the value that doesn't
# matter, and $all is the one that decides the result all by itself.
sub combine {
  local($operator, $null, $all, @operand) = @_;
  local(%seen, @result, $other);
  foreach (@operand) {
    return $all if $_ eq $all;
    next if $_ eq $null || $seen{$_}++;
    push(@result, $_);
    # See if its inverse is there, too, if it's just a single thing.
    next unless /^!*(\w+|([(]([^()]++|(?2))*[)]))$/;
    $other = /^!(.*)$/s? $1: "!$_";
    return $all if $seen{$other};
  }
  return $null unless @result;
  return join($operator, @result);
}

sub pterm {
  local($indent) = @_;
  local(@operand) = (&nterm($indent));
  local($tindent);
  # A pterm is an nterm possibly followed by "&" and more nterms.
  while ($rh =~ s/^\s*[&]\s*//) {
    # Since we don't newline, must adjust indentation.
    $tindent = join(" & ", @operand); $tindent =~ s/./ /g;
    push(@operand, &nterm("$indent   $tindent"));
  }
  return &combine(" & ", "'b'1", "'b'0", @operand);
}

sub orterm {
  local($indent) = @_;
  local(@operand) = (&pterm($indent));
  # A orterm is an pterm possibly followed by "#" and more pterms.
  while ($rh =~ s/^\s*[#]\s*//) {
    push(@operand, &pterm("$indent  "));
  }
  return &combine("\n$indent # ", "'b'0", "'b'1", @operand);
}

# Negate an expression, which may be more than a single term.
sub negate {
  local($exp) = @_;
  $exp = "($exp)" if $exp =~ /[&\$#]/;
  $exp = "!$exp";
  $exp =~ s/^!!//;
  return $exp;
}

sub expression {
  local($indent) = @_;
  local($lo) = &orterm($indent);
  local($ro);
  # An expression is an orterm possibly followed by "$" and more orterms.
  while ($rh =~ s/^\s*\$\s*//) {
    $ro = &orterm("$indent  ");
warn "expression: lo: $lo, ro: $ro\n" if $edebug;
    if ($lo eq "'b'0") {
      # $ro is the result.
      $lo = $ro;
    } elsif ($lo eq "'b'1") {
      # !$ro is the result.
      $lo = &negate($ro);
    } elsif ($ro eq "'b'0") {
      # $ro does not affect the result.
    } elsif ($ro eq "'b'1") {
      # !$lo is the result.
      $lo = &negate($lo);
    } else {
      # Both $lo and $ro affect the result.
      $lo .= "\n$indent \$ $ro";
    }
  }
  return $lo;
}

$qcode = "";
sub qcode {
  local($code) = @_;
  local($lh, $rh);
  # Nothing to do if the output isn't connected.
  return if $code =~ /^\s*!?\s*([.]\w+)?\s*=/;
  # ... or if it's a +3V.
  return if $code =~ /^\s*'b'1\s*=/;
  # Simple peep-hole optimizations.
  $code =~ s/\n\s*(?=\S)/ /g unless $code =~ m:/[*]:; # Might be several lines
  if (($lh, $rh) = $code =~ /^(.*=)\s*(.*)\r*$/) {
    $indent = $lh; $indent =~ s/./ /g; $indent =~ s/  $//;
    $rh = &expression($indent);
    $code = "$lh $rh;\n";
  }
  $code =~ s/\r$//g;
  $code =~ s/\n/\r\n/g;
  $qcode .= $code;
}

#Tests for expression optimizer.
#&qcode("uf.d = 'b'0&'b'0 # tp_ba1&renamed0&!'b'0 # uf&!renamed0&!'b'0;\n");
#&qcode("uf.d = tp_ba1&renamed0 # uf&!renamed0;\n");
#exit 1;

sub pinnode {
  local($signal) = @_;
  return if defined $con{$signal};
  return if $signal !~ /\w/ || $pinnode{$signal};
  print "node $signal;\r\n";
  $pinnode{$signal} = 1;
}

#
# These are for describing a module by the chips that are on it.
#
# Make up names for outputs that are used inside of the module, in case
# their pads aren't connected.
sub need {
  foreach (@_) {
    $pad{$_} = &internal(1) unless defined $pad{$_};
  }
}

# Make up names for signals that don't leave the module, like "h15__2".
sub internal {
  local($count) = @_;
  local(@names) = map {"${part}__" . ++$internal{$part}} (1..$count);
  return wantarray? @names: $names[0];
}

# Use the template for a chip.  The pads can be signals or expressions.
sub chip {
  local($chip, @pads) = @_;
  local(%pad) = ();
  while (@pads) {
    local($number, $signal) = splice(@pads, 0, 2);
    $pad{$number} = $signal if defined $signal;
  }
  &$chip;
}

#
# These functions emit equations equivalent to their function.
# The %pad is initialized with the signals associated with each
# pad of the device instantiation.
#
require "lbr.pl" if -f "lbr.pl";

sub sn7400 {
  &qcode("$pad{3} = !($pad{1} & $pad{2});\n") if defined $pad{3};
  &qcode("$pad{6} = !($pad{4} & $pad{5});\n") if defined $pad{6};
  &qcode("$pad{8} = !($pad{9} & $pad{10});\n") if defined $pad{8};
  &qcode("$pad{11} = !($pad{12} & $pad{13});\n") if defined $pad{11};
}
$hidden{'sn7400'} = 0;

sub sn74h00 {
  &sn7400;
}
$hidden{'sn74h00'} = 0;

sub sn7401 {
  &ocassign($pad{1}, "$pad{2} & $pad{3}") if defined $pad{1};
  &ocassign($pad{4}, "$pad{5} & $pad{6}") if defined $pad{4};
  &ocassign($pad{10}, "$pad{8} & $pad{9}") if defined $pad{10};
  &ocassign($pad{13}, "$pad{11} & $pad{12}") if defined $pad{13};
}
$hidden{'sn7401'} = 0;

sub sn97401 {
  &sn7401;
}
$hidden{'sn97401'} = 0;

sub sn97401n {
  &sn7401;
}
$hidden{'sn97401n'} = 0;

sub sn7402 {
  &qcode("$pad{1} = !($pad{2} # $pad{3});\n") if defined $pad{1};
  &qcode("$pad{4} = !($pad{5} # $pad{6});\n") if defined $pad{4};
  &qcode("$pad{10} = !($pad{8} # $pad{9});\n") if defined $pad{10};
  &qcode("$pad{13} = !($pad{11} # $pad{12});\n") if defined $pad{13};
}
$hidden{'sn7402'} = 0;

sub sn74hct02 {
  &sn7402;
}
$hidden{'sn74hct02'} = 0;

sub sn7404 {
  &qcode("$pad{2} = !$pad{1};\n") if defined $pad{2};
  &qcode("$pad{4} = !$pad{3};\n") if defined $pad{4};
  &qcode("$pad{6} = !$pad{5};\n") if defined $pad{6};
  &qcode("$pad{8} = !$pad{9};\n") if defined $pad{8};
  &qcode("$pad{10} = !$pad{11};\n") if defined $pad{10};
  &qcode("$pad{12} = !$pad{13};\n") if defined $pad{12};
}
$hidden{'sn7404'} = 0;

sub sn74h04 {
  &sn7404;
}
$hidden{'sn74h04'} = 0;

# sn7405 is basically a low current sn7406
sub sn7405 {
  &sn7406;
}
$hidden{'sn7405'} = 0;


sub sn7406 {
  &ocassign($pad{2}, $pad{1}) if defined $pad{2};
  &ocassign($pad{4}, $pad{3}) if defined $pad{4};
  &ocassign($pad{6}, $pad{5}) if defined $pad{6};
  &ocassign($pad{8}, $pad{9}) if defined $pad{8};
  &ocassign($pad{10}, $pad{11}) if defined $pad{10};
  &ocassign($pad{12}, $pad{13}) if defined $pad{12};
}
$hidden{'sn7406'} = 0;

sub sn7407 {
  &ocassign($pad{2}, "!$pad{1}") if defined $pad{2};
  &ocassign($pad{4}, "!$pad{3}") if defined $pad{4};
  &ocassign($pad{6}, "!$pad{5}") if defined $pad{6};
  &ocassign($pad{8}, "!$pad{9}") if defined $pad{8};
  &ocassign($pad{10}, "!$pad{11}") if defined $pad{10};
  &ocassign($pad{12}, "!$pad{13}") if defined $pad{12};
}
$hidden{'sn7407'} = 0;

sub sn7408 {
  &qcode("$pad{3} = ($pad{1} & $pad{2});\n") if defined $pad{3};
  &qcode("$pad{6} = ($pad{4} & $pad{5});\n") if defined $pad{6};
  &qcode("$pad{8} = ($pad{9} & $pad{10});\n") if defined $pad{8};
  &qcode("$pad{11} = ($pad{12} & $pad{13});\n") if defined $pad{11};
}
$hidden{'sn7408'} = 0;

sub sn7410 {
  &qcode("$pad{12} = !($pad{1} & $pad{2} & $pad{13});\n") if defined $pad{12};
  &qcode("$pad{ 6} = !($pad{3} & $pad{4} & $pad{5});\n") if defined $pad{6};
  &qcode("$pad{ 8} = !($pad{9} & $pad{10} & $pad{11});\n") if defined $pad{8};
}
$hidden{'sn7410'} = 0;

sub sn74h10 {
  &sn7410;
}
$hidden{'sn74h10'} = 0;

sub sn7411 {
  &qcode("$pad{12} = $pad{1} & $pad{2} & $pad{13};\n") if defined $pad{12};
  &qcode("$pad{ 6} = $pad{3} & $pad{4} & $pad{5};\n") if defined $pad{6};
  &qcode("$pad{ 8} = $pad{9} & $pad{10} & $pad{11};\n") if defined $pad{8};
}
$hidden{'sn7411'} = 0;

sub sn74h11 {
  &sn7411;
}
$hidden{'sn74h11'} = 0;

sub sn7412 {
  &ocassign($pad{12}, "$pad{1} & $pad{2} & $pad{13}") if defined $pad{12};
  &ocassign($pad{ 6}, "$pad{3} & $pad{4} & $pad{5}") if defined $pad{6};
  &ocassign($pad{ 8}, "$pad{9} & $pad{10} & $pad{11}") if defined $pad{8};
}
$hidden{'sn7412'} = 0;

# TODO: sn7414

sub sn7416 {
  &sn7406;
}
$hidden{'sn7416'} = 0;

sub sn7417 {
  &sn7407;
}
$hidden{'sn7417'} = 0;

sub sn7420 {
  &qcode("$pad{6} = !($pad{1} & $pad{2} & $pad{4} & $pad{5});\n")
    if defined $pad{6};
  &qcode("$pad{8} = !($pad{9} & $pad{10} & $pad{12} & $pad{13});\n")
    if defined $pad{8};
}
$hidden{'sn7420'} = 0;

sub sn7420n {
  &sn7420;
}
$hidden{'sn7420n'} = 0;

sub sn74h20 {
  &sn7420;
}
$hidden{'sn74h20'} = 0;

sub sn7421 {
  &qcode("$pad{6} = $pad{1} & $pad{2} & $pad{4} & $pad{5};\n")
    if defined $pad{6};
  &qcode("$pad{8} = $pad{9} & $pad{10} & $pad{12} & $pad{13};\n")
    if defined $pad{8};
}
$hidden{'sn7421'} = 0;

sub sn74h21 {
  &sn7421;
}
$hidden{'sn74h21'} = 0;

sub sn7427 {
  &qcode("$pad{12} = !($pad{1} # $pad{2} # $pad{13});\n") if defined $pad{12};
  &qcode("$pad{ 6} = !($pad{3} # $pad{4} # $pad{5});\n") if defined $pad{6};
  &qcode("$pad{ 8} = !($pad{9} # $pad{10} # $pad{11});\n") if defined $pad{8};
}
$hidden{'sn7427'} = 0;

sub sn7430 {
  &qcode("$pad{8} = !($pad{1} & $pad{2} & $pad{3} & $pad{4} & $pad{5} & $pad{6} & $pad{11} & $pad{12});\n");
}
$hidden{'sn7430'} = 0;

sub sn74h30 {
  &sn7430;
}
$hidden{'sn74h30'} = 0;


sub sn7432n {
  &qcode("$pad{3} = $pad{1} # $pad{2};\n") if defined $pad{3};
  &qcode("$pad{6} = $pad{4} # $pad{5};\n") if defined $pad{6};
  &qcode("$pad{8} = $pad{9} # $pad{10};\n") if defined $pad{8};
  &qcode("$pad{11} = $pad{12} # $pad{13};\n") if defined $pad{11};
}
$hidden{'sn7432n'} = 0;

sub sn7432 {
  &sn7432n;
}
$hidden{'sn7432'} = 0;

sub sn74hct32 {
  &sn7432n;
}
$hidden{'sn74hct32'} = 0;

sub sn7437 {
  &sn7400;
}
$hidden{'sn7437'} = 0;

sub sn7438 {
  &ocassign($pad{3}, "$pad{1} & $pad{2}") if defined $pad{3};
  &ocassign($pad{6}, "$pad{4} & $pad{5}") if defined $pad{6};
  &ocassign($pad{8}, "$pad{9} & $pad{10}") if defined $pad{8};
  &ocassign($pad{11}, "$pad{12} & $pad{13}") if defined $pad{11};
}
$hidden{'sn7438'} = 0;

sub sn7440 {
  &sn7420;
}
$hidden{'sn7440'} = 0;

sub sn74h40 {
  &sn7440;
}
$hidden{'sn74h40'} = 0;
sub sn74h40n {
  &sn7440;
}
$hidden{'sn74h40n'} = 0;

sub sn7442 {
  &qcode("!$pad{1} = !$pad{12} & !$pad{13} & !$pad{14} & !$pad{15};\n") if defined $pad{1};
  &qcode("!$pad{2} = !$pad{12} & !$pad{13} & !$pad{14} & $pad{15};\n") if defined $pad{2};
  &qcode("!$pad{3} = !$pad{12} & !$pad{13} & $pad{14} & !$pad{15};\n") if defined $pad{3};
  &qcode("!$pad{4} = !$pad{12} & !$pad{13} & $pad{14} & $pad{15};\n") if defined $pad{4};
  &qcode("!$pad{5} = !$pad{12} & $pad{13} & !$pad{14} & !$pad{15};\n") if defined $pad{5};
  &qcode("!$pad{6} = !$pad{12} & $pad{13} & !$pad{14} & $pad{15};\n") if defined $pad{6};
  &qcode("!$pad{7} = !$pad{12} & $pad{13} & $pad{14} & !$pad{15};\n") if defined $pad{7};
  &qcode("!$pad{9} = !$pad{12} & $pad{13} & $pad{14} & $pad{15};\n") if defined $pad{9};
  &qcode("!$pad{10} = $pad{12} & !$pad{13} & !$pad{14} & !$pad{15};\n") if defined $pad{10};
  &qcode("!$pad{11} = $pad{12} & !$pad{13} & !$pad{14} & $pad{15};\n") if defined $pad{11};
}
$hidden{'sn7442'} = 0;

sub sn7450 {
  # The expander pins are only on the first gate, and work like sn7453.
  if (defined $pad{11} || defined $pad{12}) {
    $pad{11} = &gnext unless defined $pad{11};
    $pad{12} = &gnext unless defined $pad{12};
    $oc{$pad{11}} = 1;
    $oc{$pad{12}} = 1;
    &ocassign($pad{11}, "$pad{1}&$pad{13} # $pad{9}&$pad{10}");
    &ocassign($pad{12}, $pad{11});
    &qcode("$pad{8} = $pad{11};\n") if defined $pad{8};
  } else {
    &qcode("!$pad{8} = $pad{1}&$pad{13} # $pad{9}&$pad{10};\n") if defined $pad{8};
  }
  &qcode("!$pad{6} = $pad{2}&$pad{3} # $pad{4}&$pad{5};\n") if defined $pad{6};
}
$hidden{'sn7450'} = 0;

sub sn74h50 {
  &sn7450;
}
$hidden{'sn74h50'} = 0;

sub sn7452 {
  # X is frequently NC.
  if (defined $pad{9}) {
    $oc{$pad{9}} = 1;
    &ocassign($pad{9}, "$pad{1}&$pad{2} # $pad{3}&$pad{4}&$pad{5} # $pad{10}&$pad{11} # $pad{12}&$pad{13}");
    &qcode("$pad{8} = !$pad{9}");
  } else {
    $pad{9} = "'b'1" unless defined $pad{9};
    &qcode("$pad{8} = $pad{1}&$pad{2} # $pad{3}&$pad{4}&$pad{5} # $pad{10}&$pad{11} # $pad{12}&$pad{13}");
  }
}
$hidden{'sn7452'} = 0;

sub sn74h52 {
  &sn7452;
}
$hidden{'sn74h52'} = 0;

sub sn7453 {
  # X and X\ are frequently NC, and then it is just a gate.
  if (!defined $pad{11} && !defined $pad{12}) {
    &qcode("$pad{8} = !(" . "$pad{1}&$pad{13} # $pad{2}&$pad{3} # $pad{4}&$pad{5} # $pad{9}&$pad{10}" . ");\n");
    return;
  }
  $pad{11} = &gnext unless defined $pad{11};
  $pad{12} = &gnext unless defined $pad{12};
  $oc{$pad{11}} = 1;
  $oc{$pad{12}} = 1;
  &ocassign($pad{11}, "$pad{1}&$pad{13} # $pad{2}&$pad{3} # $pad{4}&$pad{5} # $pad{9}&$pad{10}");
  &ocassign($pad{12}, $pad{11});
  &qcode("$pad{8} = $pad{11};\n");
}
$hidden{'sn7453'} = 0;

sub sn74h53 {
  # X and X\ are frequently NC, and then it is just a gate.
  if (!defined $pad{11} && !defined $pad{12}) {
    &qcode("$pad{8} = !(" . "$pad{1}&$pad{13} # $pad{2}&$pad{3} # $pad{4}&$pad{5}&$pad{6} # $pad{9}&$pad{10}" . ");\n");
    return;
  }
  $pad{11} = &gnext unless defined $pad{11};
  $pad{12} = &gnext unless defined $pad{12};
  $oc{$pad{11}} = 1;
  $oc{$pad{12}} = 1;
  &ocassign($pad{11}, "$pad{1}&$pad{13} # $pad{2}&$pad{3} # $pad{4}&$pad{5}&$pad{6} # $pad{9}&$pad{10}");
  &ocassign($pad{12}, $pad{11});
  &qcode("$pad{8} = $pad{11};\n");
}
$hidden{'sn74h53'} = 0;

sub sn74h55 {
  # X and X\ are frequently NC, but we'll need a name.
  $pad{5} = &gnext unless defined $pad{5};
  $pad{9} = &gnext unless defined $pad{9};
  $oc{$pad{5}} = 1;
  $oc{$pad{9}} = 1;
  &ocassign($pad{5}, "$pad{1}&$pad{2}&$pad{3}&$pad{4} # $pad{10}&$pad{11}&$pad{12}&$pad{13}");
  &ocassign($pad{9}, $pad{5});
  &qcode("$pad{8} = $pad{5};\n");
}
$hidden{'sn74h55'} = 0;

# TODO: sn75als057

# 4 input AO Expander
sub sn7460 {
  # X and X\ will need a name.
  $pad{11} = &gnext unless defined $pad{11};
  $pad{12} = &gnext unless defined $pad{12};
  $oc{$pad{11}} = 1;
  $oc{$pad{12}} = 1;
  &ocassign($pad{11}, "$pad{1}&$pad{2}&$pad{3}&$pad{13}");
  &ocassign($pad{12}, $pad{11});
  $pad{10} = &gnext unless defined $pad{10};
  $pad{9} = &gnext unless defined $pad{9};
  $oc{$pad{10}} = 1;
  $oc{$pad{9}} = 1;
  &ocassign($pad{10}, "$pad{4}&$pad{5}&$pad{6}&$pad{8}");
  &ocassign($pad{9}, $pad{10});
}
$hidden{'sn7460'} = 0;

sub sn74h60 {
  &sn7460;
}
$hidden{'sn74h60'} = 0;

# 2-3-3-2 AO Expander
sub sn7462 {
  # X and X\ will need a name.
  $pad{6} = &gnext unless defined $pad{6};
  $pad{8} = &gnext unless defined $pad{8};
  $oc{$pad{6}} = 1;
  $oc{$pad{8}} = 1;
  &ocassign($pad{6}, "$pad{1}&$pad{2} # $pad{3}&$pad{4}&$pad{5} # $pad{9}&$pad{10}&$pad{11} # $pad{12}&$pad{13}");
  &ocassign($pad{8}, $pad{6});
}
$hidden{'sn7462'} = 0;

sub sn74h62 {
  &sn7462;
}
$hidden{'sn74h62'} = 0;

sub sn7470 {
  if (defined $pad{6} && !defined $pad{8}) {
    &pinnode($pad{6});
    &qcode("$pad{6}.ap = !$pad{2};\n") if defined $pad{2};
    &qcode("$pad{6}.ar = !$pad{13};\n") if defined $pad{13};
    &qcode("$pad{6}.ck = $pad{12};\n");
    &qcode("$pad{6}.k = $pad{3}&$pad{4}&!$pad{5};\n");
    &qcode("$pad{6}.j = $pad{11}&$pad{10}&!$pad{9};\n");
  } elsif (defined $pad{8}) {
    &pinnode($pad{8});
    &qcode("$pad{8}.ar = !$pad{2};\n") if defined $pad{2};
    &qcode("$pad{8}.ap = !$pad{13};\n") if defined $pad{13};
    &qcode("$pad{8}.ck = $pad{12};\n");
    &qcode("$pad{8}.j = $pad{3}&$pad{4}&!$pad{5};\n");
    &qcode("$pad{8}.k = $pad{11}&$pad{10}&!$pad{9};\n");
    &qcode("$pad{6} = !$pad{8};\n") if defined $pad{6};
  }
}
$hidden{'sn7470'} = 0;

sub sn7472 {
  # Note: Negative going clock transition!
  if (defined $pad{6} && !defined $pad{8}) {
    &pinnode($pad{6});
    &qcode("$pad{6}.ap = !$pad{2};\n") if defined $pad{2};
    &qcode("$pad{6}.ar = !$pad{13};\n") if defined $pad{13};
    &qcode("$pad{6}.ck = !$pad{12};\n");
    &qcode("$pad{6}.k = $pad{3}&$pad{4}&$pad{5};\n");
    &qcode("$pad{6}.j = $pad{9}&$pad{10}&$pad{11};\n");
  } elsif (defined $pad{8}) {
    &pinnode($pad{8});
    &qcode("$pad{8}.ar = !$pad{2};\n") if defined $pad{2};
    &qcode("$pad{8}.ap = !$pad{13};\n") if defined $pad{13};
    &qcode("$pad{8}.ck = !$pad{12};\n");
    &qcode("$pad{8}.j = $pad{3}&$pad{4}&$pad{5};\n");
    &qcode("$pad{8}.k = $pad{9}&$pad{10}&$pad{11};\n");
    &qcode("$pad{6} = !$pad{8};\n") if defined $pad{6};
  }
}
$hidden{'sn7472'} = 0;

sub sn74h72 {
  &sn7472;
}
$hidden{'sn74h72'} = 0;

sub sn7473 {
  # Note: Negative going clock transition!
  if (defined $pad{13} && !defined $pad{12}) {
    &pinnode($pad{13});
    &qcode("$pad{13}.ap = !$pad{2};\n") if defined $pad{2};
    &qcode("$pad{13}.ck = !$pad{1};\n");
    &qcode("$pad{13}.j = $pad{3};\n");
    &qcode("$pad{13}.k = $pad{14};\n");
  } elsif (defined $pad{12}) {
    &pinnode($pad{12});
    &qcode("$pad{12}.ar = !$pad{2};\n") if defined $pad{2};
    &qcode("$pad{12}.j = $pad{14};\n");
    &qcode("$pad{12}.k = $pad{3};\n");
    &qcode("$pad{12}.ck = !$pad{1};\n");
    &qcode("$pad{13} = !$pad{12};\n") if defined $pad{13};
  }
  if (defined $pad{8} && !defined $pad{9}) {
    &pinnode($pad{8});
    &qcode("$pad{8}.ap = !$pad{6};\n") if defined $pad{6};
    &qcode("$pad{8}.ck = !$pad{5};\n");
    &qcode("$pad{8}.j = $pad{10};\n");
    &qcode("$pad{8}.k = $pad{7};\n");
  } elsif (defined $pad{9}) {
    &pinnode($pad{9});
    &qcode("$pad{9}.ar = !$pad{6};\n") if defined $pad{6};
    &qcode("$pad{9}.j = $pad{7};\n");
    &qcode("$pad{9}.k = $pad{10};\n");
    &qcode("$pad{9}.ck = !$pad{5};\n");
    &qcode("$pad{8} = !$pad{9};\n") if defined $pad{8};
  }
}
$hidden{'sn7473'} = 0;

sub sn7474 {
  if (defined $pad{6} && !defined $pad{5}) {
    &pinnode($pad{6});
    &qcode("$pad{6}.ap = !$pad{1};\n") if defined $pad{1};
    $pad{2} = "'b'1" unless defined $pad{2};
    &qcode("$pad{6}.d = !$pad{2};\n");
    &qcode("$pad{6}.ck = $pad{3};\n");
    &qcode("$pad{6}.ar = !$pad{4};\n") if defined $pad{4};
  } elsif (defined $pad{5}) {
    &pinnode($pad{5});
    &qcode("$pad{5}.ar = !$pad{1};\n") if defined $pad{1};
    $pad{2} = "'b'1" unless defined $pad{2};
    &qcode("$pad{5}.d = $pad{2};\n");
    &qcode("$pad{5}.ck = $pad{3};\n");
    &qcode("$pad{5}.ap = !$pad{4};\n") if defined $pad{4};
    &qcode("$pad{6} = !$pad{5};\n") if defined $pad{6};
  }
  if (defined $pad{8} && !defined $pad{9}) {
    &pinnode($pad{8});
    &qcode("$pad{8}.ap = !$pad{13};\n") if defined $pad{13};
    $pad{12} = "'b'1" unless defined $pad{12};
    &qcode("$pad{8}.d = !$pad{12};\n");
    &qcode("$pad{8}.ck = $pad{11};\n");
    &qcode("$pad{8}.ar = !$pad{10};\n") if defined $pad{10};
  } elsif (defined $pad{9}) {
    &pinnode($pad{9});
    &qcode("$pad{9}.ar = !$pad{13};\n") if defined $pad{13};
    $pad{12} = "'b'1" unless defined $pad{12};
    &qcode("$pad{9}.d = $pad{12};\n");
    &qcode("$pad{9}.ck = $pad{11};\n");
    &qcode("$pad{9}.ap = !$pad{10};\n") if defined $pad{10};
    &qcode("$pad{8} = !$pad{9};\n") if defined $pad{8};
  }
}
$hidden{'sn7474'} = 0;

sub sn74h74 {
  &sn7474;
}
$hidden{'sn74h74'} = 0;

sub sn7475 {
  # We need Qa..Qd even if their pads are NC.
  $pad{16} = &gnext unless defined $pad{16};
  $pad{15} = &gnext unless defined $pad{15};
  $pad{10} = &gnext unless defined $pad{10};
  $pad{9} = &gnext unless defined $pad{9};
  # These are registers.
  &pinnode($pad{16});
  &pinnode($pad{15});
  &pinnode($pad{10});
  &pinnode($pad{9});
  # Now the hair
  &qcode("$pad{16}.ap = $pad{13} &  $pad{2};\n") if defined $pad{2};
  &qcode("$pad{16}.ar = $pad{13} & !$pad{2};\n") if defined $pad{2};
  &qcode("$pad{16}.ck = 'b'0;\n");
  &qcode("$pad{16}.d = 'b'0;\n");
  &qcode("$pad{15}.ap = $pad{13} &  $pad{3};\n") if defined $pad{3};
  &qcode("$pad{15}.ar = $pad{13} & !$pad{3};\n") if defined $pad{3};
  &qcode("$pad{15}.ck = 'b'0;\n");
  &qcode("$pad{15}.d = 'b'0;\n");
  &qcode("$pad{10}.ap = $pad{4} &  $pad{6};\n") if defined $pad{6};
  &qcode("$pad{10}.ar = $pad{4} & !$pad{6};\n") if defined $pad{6};
  &qcode("$pad{10}.ck = 'b'0;\n");
  &qcode("$pad{10}.d = 'b'0;\n");
  &qcode("$pad{9}.ap = $pad{4} &  $pad{7};\n") if defined $pad{7};
  &qcode("$pad{9}.ar = $pad{4} & !$pad{7};\n") if defined $pad{7};
  &qcode("$pad{9}.ck = 'b'0;\n");
  &qcode("$pad{9}.d = 'b'0;\n");
  &qcode("$pad{1} = !$pad{16};\n") if defined $pad{1};
  &qcode("$pad{14} = !$pad{15};\n") if defined $pad{14};
  &qcode("$pad{11} = !$pad{10};\n") if defined $pad{11};
  &qcode("$pad{8} = !$pad{9};\n") if defined $pad{8};
}
$hidden{'sn7475'} = 0;

sub sn7476 {
  # Note: Negative going clock transition!
  if (defined $pad{14} && !defined $pad{15}) {
    &pinnode($pad{14});
    &qcode("$pad{14}.ap = !$pad{3};\n") if defined $pad{3};
    &qcode("$pad{14}.k = $pad{4};\n");
    &qcode("$pad{14}.j = $pad{16};\n");
    &qcode("$pad{14}.ck = !$pad{1};\n");
    &qcode("$pad{14}.ar = !$pad{2};\n") if defined $pad{2};
  } elsif (defined $pad{15}) {
    &pinnode($pad{15});
    &qcode("$pad{15}.ar = !$pad{3};\n") if defined $pad{3};
    &qcode("$pad{15}.j = $pad{4};\n");
    &qcode("$pad{15}.k = $pad{16};\n");
    &qcode("$pad{15}.ck = !$pad{1};\n");
    &qcode("$pad{15}.ap = !$pad{2};\n") if defined $pad{2};
    &qcode("$pad{14} = !$pad{15};\n") if defined $pad{14};
  }
  if (defined $pad{10} && !defined $pad{11}) {
    &pinnode($pad{10});
    &qcode("$pad{10}.ap = !$pad{8};\n") if defined $pad{8};
    &qcode("$pad{10}.k = $pad{9};\n");
    &qcode("$pad{10}.j = $pad{12};\n");
    &qcode("$pad{10}.ck = !$pad{6};\n");
    &qcode("$pad{10}.ar = !$pad{7};\n") if defined $pad{7};
  } elsif (defined $pad{11}) {
    &pinnode($pad{11});
    &qcode("$pad{11}.ar = !$pad{8};\n") if defined $pad{8};
    &qcode("$pad{11}.j = $pad{9};\n");
    &qcode("$pad{11}.k = $pad{12};\n");
    &qcode("$pad{11}.ck = !$pad{6};\n");
    &qcode("$pad{11}.ap = !$pad{7};\n") if defined $pad{7};
    &qcode("$pad{10} = !$pad{11};\n") if defined $pad{10};
  }
}
$hidden{'sn7476'} = 0;

sub sn7482 {
  $temp = &gnext;
  &qcode("$pad{1} = $pad{5} \$ $pad{2} \$ $pad{3};\n");
  &qcode("$temp = $pad{5}&$pad{2} # $pad{2}&$pad{3} # $pad{5}&$pad{3};\n");
  &qcode("$pad{12} = $pad{13} \$ $pad{14} \$ $temp;\n");
  &qcode("$pad{10} = $temp&$pad{13} # $pad{13}&$pad{14} # $pad{14}&$temp;\n");
}
$hidden{'sn7482'} = 0;

# 4 bit full adder.
# LSB a1=10 a2=8 a3=3 a4=1  MSB
# LSB b1=11 b2=7 b3=4 b4=16 MSB
# LSB s1=9  s2=6 s3=2 s4=15 MSB
# c0=13 c4=14
sub sn7483 {
  &qcode("$pad{ 9} = $pad{10} \$ $pad{11} \$ $pad{13};\n");
# If these carry terms are too slow, use the more complex
# look-ahead gating from the data sheet.
  $temp1 = &gnext;
  &qcode("$temp1 = $pad{10}&$pad{11} # $pad{10}&$pad{13} # $pad{11}&$pad{13};\n");
  &qcode("$pad{ 6} = $pad{ 8} \$ $pad{ 7} \$ $temp1;\n");
  $temp2 = &gnext;
  &qcode("$temp2 = $pad{8}&$pad{7} # $pad{8}&$temp1 # $pad{7}&$temp1;\n");
  &qcode("$pad{ 2} = $pad{ 3} \$ $pad{ 4} \$ $temp2;\n");
  $temp3 = &gnext;
  &qcode("$temp3 = $pad{3}&$pad{4} # $pad{3}&$temp2 # $pad{4}&$temp2;\n");
  &qcode("$pad{15} = $pad{ 1} \$ $pad{16} \$ $temp3;\n");
  &qcode("$pad{14} = $pad{1}&$pad{16} # $pad{1}&$temp3 # $pad{16}&$temp3;\n");
}
$hidden{'sn7483'} = 0;

sub sn7485 {
  ($n3e, $n2e, $n1e, $n0e) = (&gnext, &gnext, &gnext, &gnext);
  print "node $n3e, $n2e, $n1e, $n0e;\r\n";
  &qcode("$n3e = $pad{1}&!$pad{15} # !$pad{1}&$pad{15};\n");
  &qcode("$n2e = $pad{14}&!$pad{13} # !$pad{14}&$pad{13};\n");
  &qcode("$n1e = $pad{11}&!$pad{12} # !$pad{11}&$pad{12};\n");
  &qcode("$n0e = $pad{9}&!$pad{10} # !$pad{9}&$pad{10};\n");
  &qcode("$pad{6} = $pad{3} & !$n3e & !$n2e & !$n1e & !$n0e;\n")
    if defined $pad{6};
  &qcode("$pad{5} = !$pad{3} & !$pad{2} & !$n3e & !$n2e & !$n1e & !$n0e  # !$pad{9} & !$n3e & !$n2e & !$n1e & $n0e  # !$pad{11} & !$n3e & !$n2e & $n1e  # !$pad{14} & !$n3e & $n2e  # !$pad{1} & $n3e;\n") if defined $pad{5};
  &qcode("$pad{7} = !$pad{3} & !$pad{4} & !$n3e & !$n2e & !$n1e & !$n0e  # $pad{9} & !$n3e & !$n2e & !$n1e & $n0e  # $pad{11} & !$n3e & !$n2e & $n1e  # $pad{14} & !$n3e & $n2e  # $pad{1} & $n3e;\n") if defined $pad{7};
}
$hidden{'sn7485'} = 0;

sub sn7486 {
  &qcode("$pad{3} = $pad{1} \$ $pad{2};\n") if defined $pad{3};
  &qcode("$pad{6} = $pad{4} \$ $pad{5};\n") if defined $pad{6};
  &qcode("$pad{8} = $pad{9} \$ $pad{10};\n") if defined $pad{8};
  &qcode("$pad{11} = $pad{12} \$ $pad{13};\n") if defined $pad{11};
}
$hidden{'sn7486'} = 0;

# 4 Bit True/Complement
# If B, then !C
# else C? A : !A
# a1=2 a2=5 a3=10 a4=13
# y1=3 y2=6 y3= 9 y4=12
# b=8 c=1
sub sn7487 {
  &qcode("$pad{ 3} = $pad{8}&!$pad{1} # !$pad{8}&$pad{1}&$pad{ 2} # !$pad{8}&!$pad{1}&!$pad{2};\n");
  &qcode("$pad{ 6} = $pad{8}&!$pad{1} # !$pad{8}&$pad{1}&$pad{ 5} # !$pad{8}&!$pad{1}&!$pad{5};\n");
  &qcode("$pad{ 9} = $pad{8}&!$pad{1} # !$pad{8}&$pad{1}&$pad{10} # !$pad{8}&!$pad{1}&!$pad{10};\n");
  &qcode("$pad{12} = $pad{8}&!$pad{1} # !$pad{8}&$pad{1}&$pad{13} # !$pad{8}&!$pad{1}&!$pad{13};\n");
}
$hidden{'sn7487'} = 0;

sub sn74h87 {
  &sn7487;
}
$hidden{'sn74h87'} = 0;

# Decade Counter
# If both R9 pins are high, sets the count to 9, whatever the R0 pins are.
# For some reason QB, QC, QD, R0A, R0B are like sn7493, not sn7492.
# QD is MSB.
sub sn7490 {
  # We need Qa..Qd even if their pads are NC.
  $pad{12} = &gnext unless defined $pad{12};
  $pad{9} = &gnext unless defined $pad{9};
  $pad{8} = &gnext unless defined $pad{8};
  $pad{11} = &gnext unless defined $pad{11};
  local($r0) = "$pad{2}&$pad{3}&!($pad{6}&$pad{7})";
  local($r9) = "$pad{6}&$pad{7}";
  # These are registers.
  &pinnode($pad{12});
  &pinnode($pad{9});
  &pinnode($pad{8});
  &pinnode($pad{11});
  # Now the hair
  &qcode("$pad{12}.ck = !$pad{14};\n");
  &qcode("$pad{12}.t = 'b'1;\n");
  &qcode("$pad{12}.ar = $r0;\n");
  &qcode("$pad{12}.ap = $r9;\n");
  # These divide by 5
  &qcode("$pad{9}.ck = !$pad{1};\n");
  &qcode("$pad{9}.d  = !$pad{9}&!$pad{11};\n");
  &qcode("$pad{9}.ar = $r0 # $r9;\n");
  &qcode("$pad{8}.ck = !$pad{1};\n");
  &qcode("$pad{8}.d  = $pad{8} \$ $pad{9};\n");
  &qcode("$pad{8}.ar = $r0 # $r9;\n");
  &qcode("$pad{11}.ck = !$pad{1};\n");
  &qcode("$pad{11}.d  = $pad{8}&$pad{9};\n");
  &qcode("$pad{11}.ar = $r0;\n");
  &qcode("$pad{11}.ap = $r9;\n");
}
$hidden{'sn7490'} = 0;

# Divide-by-12 Counter
# For some reason QB, QC, QD, R0A, R0B are different than sn7493.
# Note: Negative going clock transition!
# QD is MSB.
sub sn7492 {
  # We need Qa..Qd even if their pads are NC.
  $pad{12} = &gnext unless defined $pad{12};
  $pad{11} = &gnext unless defined $pad{11};
  $pad{9} = &gnext unless defined $pad{9};
  $pad{8} = &gnext unless defined $pad{8};
  # These are registers.
  &pinnode($pad{12});
  &pinnode($pad{11});
  &pinnode($pad{9});
  &pinnode($pad{8});
  # Now the hair
  &qcode("$pad{12}.ck = !$pad{14};\n");
  &qcode("$pad{12}.t = 'b'1;\n");
  &qcode("$pad{12}.ar = $pad{6}&$pad{7};\n");
  # These divide by 6: B and C by 3, and then D by 2.  Note that this
  # isn't a binary count: DCB is 000, 001, 010, 100, 101, 110.
  &qcode("$pad{11}.ck = !$pad{1};\n");
  &qcode("$pad{11}.d  = !$pad{11}&!$pad{9};\n");
  &qcode("$pad{11}.ar = $pad{6}&$pad{7};\n");
  &qcode("$pad{9}.ck = !$pad{1};\n");
  &qcode("$pad{9}.d  = $pad{11};\n");
  &qcode("$pad{9}.ar = $pad{6}&$pad{7};\n");
  &qcode("$pad{8}.ck = !$pad{9};\n");
  &qcode("$pad{8}.t = 'b'1;\n");
  &qcode("$pad{8}.ar = $pad{6}&$pad{7};\n");
}
$hidden{'sn7492'} = 0;

# Binary Counter
# For some reason QB, QC, QD are different than sn7493.
# Note: Negative going clock transition!
# QD is MSB.
sub sn7493 {
  # We need Qa..Qd even if their pads are NC.
  $pad{12} = &gnext unless defined $pad{12};
  $pad{9} = &gnext unless defined $pad{9};
  $pad{8} = &gnext unless defined $pad{8};
  $pad{11} = &gnext unless defined $pad{11};
  # These are registers.
  &pinnode($pad{12});
  &pinnode($pad{9});
  &pinnode($pad{8});
  &pinnode($pad{11});
  # Now the hair
  &qcode("$pad{12}.ck = !$pad{14};\n");
  &qcode("$pad{12}.t = 'b'1;\n");
  &qcode("$pad{12}.ar = $pad{2} & $pad{3};\n");
  &qcode("$pad{9}.ck = !$pad{1};\n");
  &qcode("$pad{9}.t = 'b'1;\n");
  &qcode("$pad{9}.ar = $pad{2} & $pad{3};\n");
  &qcode("$pad{8}.ck = !$pad{9};\n");
  &qcode("$pad{8}.t = 'b'1;\n");
  &qcode("$pad{8}.ar = $pad{2} & $pad{3};\n");
  &qcode("$pad{11}.ck = !$pad{8};\n");
  &qcode("$pad{11}.t = 'b'1;\n");
  &qcode("$pad{11}.ar = $pad{2} & $pad{3};\n");
}
$hidden{'sn7493'} = 0;

sub sn7495 {
  # We need Qa..Qd even if their pads are NC.
  $pad{13} = &gnext unless defined $pad{13};
  $pad{12} = &gnext unless defined $pad{12};
  $pad{11} = &gnext unless defined $pad{11};
  $pad{10} = &gnext unless defined $pad{10};
  # These are registers.
  &pinnode($pad{13});
  &pinnode($pad{12});
  &pinnode($pad{11});
  &pinnode($pad{10});
  # Now the hair
  &qcode("$pad{13}.ck = !($pad{9}&!$pad{6} # $pad{8}&$pad{6});\n");
  &qcode("$pad{13}.d  = $pad{2}&$pad{6} # $pad{1}&!$pad{6};\n");
  &qcode("$pad{12}.ck = !($pad{9}&!$pad{6} # $pad{8}&$pad{6});\n");
  &qcode("$pad{12}.d  = $pad{3}&$pad{6} # $pad{13}&!$pad{6};\n");
  &qcode("$pad{11}.ck = !($pad{9}&!$pad{6} # $pad{8}&$pad{6});\n");
  &qcode("$pad{11}.d  = $pad{4}&$pad{6} # $pad{12}&!$pad{6};\n");
  &qcode("$pad{10}.ck = !($pad{9}&!$pad{6} # $pad{8}&$pad{6});\n");
  &qcode("$pad{10}.d  = $pad{5}&$pad{6} # $pad{11}&!$pad{6};\n");
}
$hidden{'sn7495'} = 0;

sub sn7496 {
  # We need Qa..Qe even if their pads are NC.
  $pad{15} = &gnext unless defined $pad{15};
  $pad{14} = &gnext unless defined $pad{14};
  $pad{13} = &gnext unless defined $pad{13};
  $pad{11} = &gnext unless defined $pad{11};
  $pad{10} = &gnext unless defined $pad{10};
  # These are registers.
  &pinnode($pad{15});
  &pinnode($pad{14});
  &pinnode($pad{13});
  &pinnode($pad{11});
  &pinnode($pad{10});
  # Now the hair
  &qcode("$pad{15}.ck = $pad{1};\n");
  &qcode("$pad{15}.d  = 'b'1;\n") unless defined $pad{9};
  &qcode("$pad{15}.d  = $pad{9};\n") if defined $pad{9};
  &qcode("$pad{15}.ap = $pad{8}&$pad{2};\n");
  &qcode("$pad{15}.ar = !$pad{8}&!$pad{16};\n");
  &qcode("$pad{14}.ck = $pad{1};\n");
  &qcode("$pad{14}.d  = $pad{15};\n");
  &qcode("$pad{14}.ap = $pad{8}&$pad{3};\n");
  &qcode("$pad{14}.ar = !$pad{8}&!$pad{16};\n");
  &qcode("$pad{13}.ck = $pad{1};\n");
  &qcode("$pad{13}.d  = $pad{14};\n");
  &qcode("$pad{13}.ap = $pad{8}&$pad{4};\n");
  &qcode("$pad{13}.ar = !$pad{8}&!$pad{16};\n");
  &qcode("$pad{11}.ck = $pad{1};\n");
  &qcode("$pad{11}.d  = $pad{13};\n");
  &qcode("$pad{11}.ap = $pad{8}&$pad{6};\n");
  &qcode("$pad{11}.ar = !$pad{8}&!$pad{16};\n");
  &qcode("$pad{10}.ck = $pad{1};\n");
  &qcode("$pad{10}.d  = $pad{11};\n");
  &qcode("$pad{10}.ap = $pad{8}&$pad{7};\n");
  &qcode("$pad{10}.ar = !$pad{8}&!$pad{16};\n");
}
$hidden{'sn7496'} = 0;

sub sn74106 {
  &sn7476;
}
$hidden{'sn74106'} = 0;

sub sn74h106 {
  &sn7476;
}
$hidden{'sn74h106'} = 0;

sub sn74125 {
  &triassign($pad{3}, "$pad{2}", "!$pad{1}") if defined $pad{3};
  &triassign($pad{6}, "$pad{5}", "!$pad{4}") if defined $pad{6};
  &triassign($pad{8}, "$pad{9}", "!$pad{10}") if defined $pad{8};
  &triassign($pad{11}, "$pad{12}", "!$pad{13}") if defined $pad{11};
}
$hidden{'sn74125'} = 0;

sub dm8093 {
  &sn74125;
}
$hidden{'dm8093'} = 0;

sub sn74138 {
  &qcode("!$pad{15} = !$pad{3} & !$pad{2} & !$pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{15};
  &qcode("!$pad{14} = !$pad{3} & !$pad{2} &  $pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{14};
  &qcode("!$pad{13} = !$pad{3} &  $pad{2} & !$pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{13};
  &qcode("!$pad{12} = !$pad{3} &  $pad{2} &  $pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{12};
  &qcode("!$pad{11} =  $pad{3} & !$pad{2} & !$pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{11};
  &qcode("!$pad{10} =  $pad{3} & !$pad{2} &  $pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{10};
  &qcode("!$pad{ 9} =  $pad{3} &  $pad{2} & !$pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{9};
  &qcode("!$pad{ 7} =  $pad{3} &  $pad{2} &  $pad{1} & !$pad{4} & !$pad{5} & $pad{6};\n") if defined $pad{7};
}
$hidden{'sn74138'} = 0;

sub sn74139 {
  &qcode("!$pad{4} = !$pad{1}&!$pad{3}&!$pad{2};\n") if defined $pad{4};
  &qcode("!$pad{5} = !$pad{1}&!$pad{3}& $pad{2};\n") if defined $pad{5};
  &qcode("!$pad{6} = !$pad{1}& $pad{3}&!$pad{2};\n") if defined $pad{6};
  &qcode("!$pad{7} = !$pad{1}& $pad{3}& $pad{2};\n") if defined $pad{7};
  &qcode("!$pad{12} = !$pad{15}&!$pad{13}&!$pad{14};\n") if defined $pad{12};
  &qcode("!$pad{11} = !$pad{15}&!$pad{13}& $pad{14};\n") if defined $pad{11};
  &qcode("!$pad{10} = !$pad{15}& $pad{13}&!$pad{14};\n") if defined $pad{10};
  &qcode("!$pad{9} = !$pad{15}& $pad{13}& $pad{14};\n") if defined $pad{9};
}
$hidden{'sn74139'} = 0;

sub sn74148 {
  &qcode("$pad{9} = !(!$pad{5}&!$pad{13}&$pad{1}&$pad{2}&$pad{3}&$pad{4}   #!$pad{5}&!$pad{11}&$pad{12}&$pad{1}&$pad{3}   #!$pad{5}&!$pad{2}&$pad{3}   #!$pad{5}&!$pad{4});\n") if defined $pad{9};
  &qcode("$pad{7} = !(!$pad{5}&$pad{12}&!$pad{13}&$pad{1}&$pad{2}&$pad{3}&$pad{4}   #!$pad{5}&!$pad{12}&$pad{1}&$pad{2}   #!$pad{5}&!$pad{3}   #!$pad{5}&!$pad{4});\n") if defined $pad{7};
  &qcode("$pad{6} = !(!$pad{5}&!$pad{2}&$pad{3}   #!$pad{5}&!$pad{1}   #!$pad{5}&!$pad{3}   #!$pad{5}&!$pad{4});\n") if defined $pad{6};
  &qcode("$pad{15} = !(!$pad{5}&$pad{10}&$pad{11}&$pad{12}&$pad{13}&$pad{1}&$pad{2}&$pad{3}&$pad{4});\n") if defined $pad{15};
  &qcode("$pad{14} = !(!$pad{5}&!$pad{13}&$pad{1}&$pad{2}&$pad{3}&$pad{4}   #!$pad{5}&!$pad{11}&$pad{12}&$pad{1}&$pad{3}   #!$pad{5}&!$pad{12}&$pad{1}&$pad{2}   #!$pad{5}&!$pad{2}&$pad{3}   #!$pad{5}&!$pad{1}   #!$pad{5}&!$pad{3}   #!$pad{5}&!$pad{4}   #!$pad{5}&!$pad{10});\n") if defined $pad{14};
}
$hidden{"sn74148"} = 0;

# 16 Input MUX.  Pin 9 high is a disable.  Output is inverted.
sub sn74150 {
  local($result) = "$pad{10} = $pad{9} # !(\n";
  $result .= "      $pad{8}&!$pad{11}&!$pad{13}&!$pad{14}&!$pad{15}\n";
  $result .= "    # $pad{7}&!$pad{11}&!$pad{13}&!$pad{14}& $pad{15}\n";
  $result .= "    # $pad{6}&!$pad{11}&!$pad{13}& $pad{14}&!$pad{15}\n";
  $result .= "    # $pad{5}&!$pad{11}&!$pad{13}& $pad{14}& $pad{15}\n";
  $result .= "    # $pad{4}&!$pad{11}& $pad{13}&!$pad{14}&!$pad{15}\n";
  $result .= "    # $pad{3}&!$pad{11}& $pad{13}&!$pad{14}& $pad{15}\n";
  $result .= "    # $pad{2}&!$pad{11}& $pad{13}& $pad{14}&!$pad{15}\n";
  $result .= "    # $pad{1}&!$pad{11}& $pad{13}& $pad{14}& $pad{15}\n";
  $result .= "    # $pad{23}& $pad{11}&!$pad{13}&!$pad{14}&!$pad{15}\n";
  $result .= "    # $pad{22}& $pad{11}&!$pad{13}&!$pad{14}& $pad{15}\n";
  $result .= "    # $pad{21}& $pad{11}&!$pad{13}& $pad{14}&!$pad{15}\n";
  $result .= "    # $pad{20}& $pad{11}&!$pad{13}& $pad{14}& $pad{15}\n";
  $result .= "    # $pad{19}& $pad{11}& $pad{13}&!$pad{14}&!$pad{15}\n";
  $result .= "    # $pad{18}& $pad{11}& $pad{13}&!$pad{14}& $pad{15}\n";
  $result .= "    # $pad{17}& $pad{11}& $pad{13}& $pad{14}&!$pad{15}\n";
  $result .= "    # $pad{16}& $pad{11}& $pad{13}& $pad{14}& $pad{15}\n";
  $result .= "    );\n";
  &qcode($result) if defined $pad{10};
}
$hidden{"sn74150"} = 0;

sub sn74151 {
  $result = $pad{5} if defined $pad{5};
  $result = "!$pad{6}" if !defined $pad{5};
  $result .= " = $pad{4} & !$pad{7} & !$pad{9} & !$pad{10} & !$pad{11}\n"; 
  $result .= "    # $pad{3}  & !$pad{7} & !$pad{9} & !$pad{10} &  $pad{11}\n"; 
  $result .= "    # $pad{2}  & !$pad{7} & !$pad{9} &  $pad{10} & !$pad{11}\n"; 
  $result .= "    # $pad{1}  & !$pad{7} & !$pad{9} &  $pad{10} &  $pad{11}\n"; 
  $result .= "    # $pad{15} & !$pad{7} &  $pad{9} & !$pad{10} & !$pad{11}\n"; 
  $result .= "    # $pad{14} & !$pad{7} &  $pad{9} & !$pad{10} &  $pad{11}\n"; 
  $result .= "    # $pad{13} & !$pad{7} &  $pad{9} &  $pad{10} & !$pad{11}\n"; 
  $result .= "    # $pad{12} & !$pad{7} &  $pad{9} &  $pad{10} &  $pad{11};\n"; 
  &qcode($result);
# &qcode("$result = $pad{4} & !$pad{7} & !$pad{11} & !$pad{10} & !$pad{9}\n"); 
# &qcode("    # $pad{3}  & !$pad{7} & !$pad{9} & !$pad{10} &  $pad{11}\n"); 
# &qcode("    # $pad{2}  & !$pad{7} & !$pad{9} &  $pad{10} & !$pad{11}\n"); 
# &qcode("    # $pad{1}  & !$pad{7} & !$pad{9} &  $pad{10} &  $pad{11}\n"); 
# &qcode("    # $pad{15} & !$pad{7} &  $pad{9} & !$pad{10} & !$pad{11}\n"); 
# &qcode("    # $pad{14} & !$pad{7} &  $pad{9} & !$pad{10} &  $pad{11}\n"); 
# &qcode("    # $pad{13} & !$pad{7} &  $pad{9} &  $pad{10} & !$pad{11}\n"); 
# &qcode("    # $pad{12} & !$pad{7} &  $pad{9} &  $pad{10} &  $pad{11};\n"); 
  &qcode("$pad{6} = !$pad{5};\n") if defined $pad{5} && defined $pad{6};
}
$hidden{'sn74151'} = 0;

#
# sn74153 is a pair of 4 input MUX.
# !g is a disable, holds output low.
# a, b are LSB, MSB of select.
# c0, c1, c2, c3 are output for 00 to 11 in B,A.
sub sn74153 {
  local($result);
  $result  = "$pad{7} = !$pad{1} & (!$pad{2}&!$pad{14}&$pad{6}\n";
  $result .= "    # !$pad{2}& $pad{14}&$pad{5}\n";
  $result .= "    #  $pad{2}&!$pad{14}&$pad{4}\n";
  $result .= "    #  $pad{2}& $pad{14}&$pad{3});\n";
  &qcode($result) if defined $pad{7};
  $result  = "$pad{9} = !$pad{15} & (!$pad{2}&!$pad{14}&$pad{10}\n";
  $result .= "    # !$pad{2}& $pad{14}&$pad{11}\n";
  $result .= "    #  $pad{2}&!$pad{14}&$pad{12}\n";
  $result .= "    #  $pad{2}& $pad{14}&$pad{13});\n";
  &qcode($result) if defined $pad{9};
}
$hidden{'sn74153'} = 0;

sub sn74154 {
  &qcode("$pad{1} = $pad{18}#$pad{19}#!(!$pad{20} & !$pad{21} & !$pad{22} & !$pad{23});\n") if defined $pad{1};
  &qcode("$pad{2} = $pad{18}#$pad{19}#!(!$pad{20} & !$pad{21} & !$pad{22} &  $pad{23});\n") if defined $pad{2};
  &qcode("$pad{3} = $pad{18}#$pad{19}#!(!$pad{20} & !$pad{21} &  $pad{22} & !$pad{23});\n") if defined $pad{3};
  &qcode("$pad{4} = $pad{18}#$pad{19}#!(!$pad{20} & !$pad{21} &  $pad{22} &  $pad{23});\n") if defined $pad{4};
  &qcode("$pad{5} = $pad{18}#$pad{19}#!(!$pad{20} &  $pad{21} & !$pad{22} & !$pad{23});\n") if defined $pad{5};
  &qcode("$pad{6} = $pad{18}#$pad{19}#!(!$pad{20} &  $pad{21} & !$pad{22} &  $pad{23});\n") if defined $pad{6};
  &qcode("$pad{7} = $pad{18}#$pad{19}#!(!$pad{20} &  $pad{21} &  $pad{22} & !$pad{23});\n") if defined $pad{7};
  &qcode("$pad{8} = $pad{18}#$pad{19}#!(!$pad{20} &  $pad{21} &  $pad{22} &  $pad{23});\n") if defined $pad{8};
  &qcode("$pad{9} = $pad{18}#$pad{19}#!( $pad{20} & !$pad{21} & !$pad{22} & !$pad{23});\n") if defined $pad{9};
  &qcode("$pad{10} = $pad{18}#$pad{19}#!( $pad{20} & !$pad{21} & !$pad{22} &  $pad{23});\n") if defined $pad{10};
  &qcode("$pad{11} = $pad{18}#$pad{19}#!( $pad{20} & !$pad{21} &  $pad{22} & !$pad{23});\n") if defined $pad{11};
  &qcode("$pad{13} = $pad{18}#$pad{19}#!( $pad{20} & !$pad{21} &  $pad{22} &  $pad{23});\n") if defined $pad{13};
  &qcode("$pad{14} = $pad{18}#$pad{19}#!( $pad{20} &  $pad{21} & !$pad{22} & !$pad{23});\n") if defined $pad{14};
  &qcode("$pad{15} = $pad{18}#$pad{19}#!( $pad{20} &  $pad{21} & !$pad{22} &  $pad{23});\n") if defined $pad{15};
  &qcode("$pad{16} = $pad{18}#$pad{19}#!( $pad{20} &  $pad{21} &  $pad{22} & !$pad{23});\n") if defined $pad{16};
  &qcode("$pad{17} = $pad{18}#$pad{19}#!( $pad{20} &  $pad{21} &  $pad{22} &  $pad{23});\n") if defined $pad{17};
}
$hidden{'sn74154'} = 0;

sub sn74155 {
  &qcode("$pad{7} = !(!$pad{3} & !$pad{13} & !$pad{2} & $pad{1});\n") if defined $pad{7};
  &qcode("$pad{6} = !(!$pad{3} &  $pad{13} & !$pad{2} & $pad{1});\n") if defined $pad{6};
  &qcode("$pad{5} = !( $pad{3} & !$pad{13} & !$pad{2} & $pad{1});\n") if defined $pad{5};
  &qcode("$pad{4} = !( $pad{3} &  $pad{13} & !$pad{2} & $pad{1});\n") if defined $pad{4};
  &qcode("$pad{9} = !(!$pad{3} & !$pad{13} & !$pad{15} & !$pad{14});\n") if defined $pad{9};
  &qcode("$pad{10} = !(!$pad{3} &  $pad{13} & !$pad{15} & !$pad{14});\n") if defined $pad{10};
  &qcode("$pad{11} = !( $pad{3} & !$pad{13} & !$pad{15} & !$pad{14});\n") if defined $pad{11};
  &qcode("$pad{12} = !( $pad{3} &  $pad{13} & !$pad{15} & !$pad{14});\n") if defined $pad{12};
}
$hidden{'sn74155'} = 0;

sub sn74157 {
  &qcode("$pad{4} = !$pad{15}&($pad{2}&!$pad{1} # $pad{3}&$pad{1});\n") if defined $pad{4};
  &qcode("$pad{7} = !$pad{15}&($pad{5}&!$pad{1} # $pad{6}&$pad{1});\n") if defined $pad{7};
  &qcode("$pad{9} = !$pad{15}&($pad{11}&!$pad{1} # $pad{10}&$pad{1});\n") if defined $pad{9};
  &qcode("$pad{12} = !$pad{15}&($pad{14}&!$pad{1} # $pad{13}&$pad{1});\n") if defined $pad{12};
}
$hidden{'sn74157'} = 0;

sub sn74161 {
  # We need Qa..Qd even if their pads are NC.
  $pad{14} = &gnext unless defined $pad{14};
  $pad{13} = &gnext unless defined $pad{13};
  $pad{12} = &gnext unless defined $pad{12};
  $pad{11} = &gnext unless defined $pad{11};
  # These are registers.
  &pinnode($pad{14});
  &pinnode($pad{13});
  &pinnode($pad{12});
  &pinnode($pad{11});
  # Now the hair
  &qcode("$pad{14}.ar = !$pad{1};\n");
  &qcode("$pad{14}.ck = $pad{2};\n");
  &qcode("$pad{14}.j = !(!$pad{3} & !$pad{9}) & (($pad{7} & $pad{10}) # !$pad{9});\n");
  &qcode("$pad{14}.k = !( $pad{3} & !$pad{9}) & (($pad{7} & $pad{10}) # !$pad{9});\n");
  &qcode("$pad{13}.ar = !$pad{1};\n");
  &qcode("$pad{13}.ck = $pad{2};\n");
  &qcode("$pad{13}.j = !(!$pad{4} & !$pad{9}) & (($pad{7} & $pad{10} & $pad{14}) # !$pad{9});\n");
  &qcode("$pad{13}.k = !( $pad{4} & !$pad{9}) & (($pad{7} & $pad{10} & $pad{14}) # !$pad{9});\n");
  &qcode("$pad{12}.ar = !$pad{1};\n");
  &qcode("$pad{12}.ck = $pad{2};\n");
  &qcode("$pad{12}.j = !(!$pad{5} & !$pad{9}) & (($pad{7} & $pad{10} & $pad{14} & $pad{13}) # !$pad{9});\n");
  &qcode("$pad{12}.k = !( $pad{5} & !$pad{9}) & (($pad{7} & $pad{10} & $pad{14} & $pad{13}) # !$pad{9});\n");
  &qcode("$pad{11}.ar = !$pad{1};\n");
  &qcode("$pad{11}.ck = $pad{2};\n");
  &qcode("$pad{11}.j = !(!$pad{6} & !$pad{9}) & (($pad{7} & $pad{10} & $pad{14} & $pad{13} & $pad{12}) # !$pad{9});\n");
  &qcode("$pad{11}.k = !( $pad{6} & !$pad{9}) & (($pad{7} & $pad{10} & $pad{14} & $pad{13} & $pad{12}) # !$pad{9});\n");
  &qcode("$pad{15} = $pad{10} & $pad{11} & $pad{12} & $pad{13} & $pad{14};\n") if defined $pad{15};
}
$hidden{'sn74161'} = 0;

# TODO: sn74163

# 8 stage shift register.
sub sn74164 {
  # We'll need Qa..Qh even if their pads are NC.
  $pad{ 3} = &gnext unless defined $pad{ 3};
  &pinnode($pad{ 3});
  &qcode("$pad{ 3}.ar = !$pad{9};\n");
  &qcode("$pad{ 3}.ck = $pad{8};\n");
  &qcode("$pad{ 3}.d = $pad{1} & $pad{2};\n");
  $pad{ 4} = &gnext unless defined $pad{ 4};
  &pinnode($pad{ 4});
  &qcode("$pad{ 4}.ar = !$pad{9};\n");
  &qcode("$pad{ 4}.ck = $pad{8};\n");
  &qcode("$pad{ 4}.d = $pad{3};\n");
  $pad{ 5} = &gnext unless defined $pad{ 5};
  &pinnode($pad{ 5});
  &qcode("$pad{ 5}.ar = !$pad{9};\n");
  &qcode("$pad{ 5}.ck = $pad{8};\n");
  &qcode("$pad{ 5}.d = $pad{4};\n");
  $pad{ 6} = &gnext unless defined $pad{ 6};
  &pinnode($pad{ 6});
  &qcode("$pad{ 6}.ar = !$pad{9};\n");
  &qcode("$pad{ 6}.ck = $pad{8};\n");
  &qcode("$pad{ 6}.d = $pad{5};\n");
  $pad{10} = &gnext unless defined $pad{10};
  &pinnode($pad{10});
  &qcode("$pad{10}.ar = !$pad{9};\n");
  &qcode("$pad{10}.ck = $pad{8};\n");
  &qcode("$pad{10}.d = $pad{6};\n");
  $pad{11} = &gnext unless defined $pad{11};
  &pinnode($pad{11});
  &qcode("$pad{11}.ar = !$pad{9};\n");
  &qcode("$pad{11}.ck = $pad{8};\n");
  &qcode("$pad{11}.d = $pad{10};\n");
  $pad{12} = &gnext unless defined $pad{12};
  &pinnode($pad{12});
  &qcode("$pad{12}.ar = !$pad{9};\n");
  &qcode("$pad{12}.ck = $pad{8};\n");
  &qcode("$pad{12}.d = $pad{11};\n");
  $pad{13} = &gnext unless defined $pad{13};
  &pinnode($pad{13});
  &qcode("$pad{13}.ar = !$pad{9};\n");
  &qcode("$pad{13}.ck = $pad{8};\n");
  &qcode("$pad{13}.d = $pad{12};\n");
}
$hidden{'sn74164'} = 0;

sub sn74173 {
  if (defined $pad{3}) {
    $tmp = &gnext;
    &pinnode($tmp);
    &qcode("$tmp.ar = $pad{15};\n") if defined $pad{15};
    &qcode("$tmp.ck = $pad{7};\n");
    &qcode("$tmp.ce = !$pad{9} & !$pad{10};\n") if defined $pad{9};
    &qcode("$tmp.d = $pad{14};\n");
    &qcode("$tmp.oe = !$pad{1} & !$pad{2};\n");
    # This should be a tri-state assign, but use ocassign for now.
    $oc{$pad{3}} = 1;
    &ocassign($pad{3}, "!$tmp & !$pad{1} & !$pad{2}");
  }
  if (defined $pad{4}) {
    $tmp = &gnext;
    &pinnode($tmp);
    &qcode("$tmp.ar = $pad{15};\n") if defined $pad{15};
    &qcode("$tmp.ck = $pad{7};\n");
    &qcode("$tmp.ce = !$pad{9} & !$pad{10};\n") if defined $pad{9};
    &qcode("$tmp.d = $pad{13};\n");
    &qcode("$tmp.oe = !$pad{1} & !$pad{2};\n");
    # This should be a tri-state assign, but use ocassign for now.
    $oc{$pad{4}} = 1;
    &ocassign($pad{4}, "!$tmp & !$pad{1} & !$pad{2}");
  }
  if (defined $pad{5}) {
    $tmp = &gnext;
    &pinnode($tmp);
    &qcode("$tmp.ar = $pad{15};\n") if defined $pad{15};
    &qcode("$tmp.ck = $pad{7};\n");
    &qcode("$tmp.ce = !$pad{9} & !$pad{10};\n") if defined $pad{9};
    &qcode("$tmp.d = $pad{12};\n");
    &qcode("$tmp.oe = !$pad{1} & !$pad{2};\n");
    # This should be a tri-state assign, but use ocassign for now.
    $oc{$pad{5}} = 1;
    &ocassign($pad{5}, "!$tmp & !$pad{1} & !$pad{2}");
  }
  if (defined $pad{6}) {
    $tmp = &gnext;
    &pinnode($tmp);
    &qcode("$tmp.ar = $pad{15};\n") if defined $pad{15};
    &qcode("$tmp.ck = $pad{7};\n");
    &qcode("$tmp.ce = !$pad{9} & !$pad{10};\n") if defined $pad{9};
    &qcode("$tmp.d = $pad{11};\n");
    &qcode("$tmp.oe = !$pad{1} & !$pad{2};\n");
    # This should be a tri-state assign, but use ocassign for now.
    $oc{$pad{6}} = 1;
    &ocassign($pad{6}, "!$tmp & !$pad{1} & !$pad{2}");
  }
}
$hidden{'sn74173'} = 0;

sub sn74174 {
  if (defined $pad{2}) {
    &pinnode($pad{2});
    &qcode("$pad{2}.ar = !$pad{1};\n") if defined $pad{1};
    &qcode("$pad{2}.ck = $pad{9};\n");
    &qcode("$pad{2}.d = $pad{3};\n");
  }
  if (defined $pad{5}) {
    &pinnode($pad{5});
    &qcode("$pad{5}.ar = !$pad{1};\n") if defined $pad{1};
    &qcode("$pad{5}.ck = $pad{9};\n");
    &qcode("$pad{5}.d = $pad{4};\n");
  }
  if (defined $pad{7}) {
    &pinnode($pad{7});
    &qcode("$pad{7}.ar = !$pad{1};\n") if defined $pad{1};
    &qcode("$pad{7}.ck = $pad{9};\n");
    &qcode("$pad{7}.d = $pad{6};\n");
  }
  if (defined $pad{10}) {
    &pinnode($pad{10});
    &qcode("$pad{10}.ar = !$pad{1};\n") if defined $pad{1};
    &qcode("$pad{10}.ck = $pad{9};\n");
    &qcode("$pad{10}.d = $pad{11};\n");
  }
  if (defined $pad{12}) {
    &pinnode($pad{12});
    &qcode("$pad{12}.ar = !$pad{1};\n") if defined $pad{1};
    &qcode("$pad{12}.ck = $pad{9};\n");
    &qcode("$pad{12}.d = $pad{13};\n");
  }
  if (defined $pad{15}) {
    &pinnode($pad{15});
    &qcode("$pad{15}.ar = !$pad{1};\n") if defined $pad{1};
    &qcode("$pad{15}.ck = $pad{9};\n");
    &qcode("$pad{15}.d = $pad{14};\n");
  }
}
$hidden{'sn74174'} = 0;

sub sn74175 {
  if (defined($pad{2}) || defined($pad{3})) {
    $pad{2} = &gnext unless defined $pad{2};
    &pinnode($pad{2});
    &qcode("$pad{2}.d = $pad{4};\n");
    &qcode("$pad{2}.ck = $pad{9};\n");
    &qcode("$pad{2}.ar = !$pad{1};\n") if defined $pad{9};
    &qcode("$pad{3} = !$pad{2};\n") if defined $pad{3};
  }
  if (defined($pad{7}) || defined($pad{6})) {
    $pad{7} = &gnext unless defined $pad{7};
    &pinnode($pad{7});
    &qcode("$pad{7}.d = $pad{5};\n");
    &qcode("$pad{7}.ck = $pad{9};\n");
    &qcode("$pad{7}.ar = !$pad{1};\n") if defined $pad{9};
    &qcode("$pad{6} = !$pad{7};\n") if defined $pad{6};
  }
  if (defined($pad{10}) || defined($pad{11})) {
    $pad{10} = &gnext unless defined $pad{10};
    &pinnode($pad{10});
    &qcode("$pad{10}.d = $pad{12};\n");
    &qcode("$pad{10}.ck = $pad{9};\n");
    &qcode("$pad{10}.ar = !$pad{1};\n") if defined $pad{9};
    &qcode("$pad{11} = !$pad{10};\n") if defined $pad{11};
  }
  if (defined($pad{15}) || defined($pad{14})) {
    $pad{15} = &gnext unless defined $pad{15};
    &pinnode($pad{15});
    &qcode("$pad{15}.d = $pad{13};\n");
    &qcode("$pad{15}.ck = $pad{9};\n");
    &qcode("$pad{15}.ar = !$pad{1};\n") if defined $pad{9};
    &qcode("$pad{14} = !$pad{15};\n") if defined $pad{14};
  }
}
$hidden{'sn74175'} = 0;

sub sn74179 {
  # We need Qa..Qd even if their pads are NC.
  $pad{5} = &gnext unless defined $pad{5};
  $pad{7} = &gnext unless defined $pad{7};
  $pad{9} = &gnext unless defined $pad{9};
  $pad{11} = &gnext unless defined $pad{11};
  # These are registers.
  &pinnode($pad{5});
  &pinnode($pad{7});
  &pinnode($pad{9});
  &pinnode($pad{11});
  # Now the hair
  &qcode("$pad{5}.ar = !$pad{1};\n");
  &qcode("$pad{5}.ck = !$pad{6};\n");
  &qcode("$pad{5}.d = $pad{4} & $pad{13} # $pad{3} & !$pad{13} & $pad{10} # $pad{5} & !$pad{13} & !$pad{10};\n");
  &qcode("$pad{7}.ar = !$pad{1};\n");
  &qcode("$pad{7}.ck = !$pad{6};\n");
  &qcode("$pad{7}.d = $pad{5} & $pad{13} # $pad{2} & !$pad{13} & $pad{10} # $pad{7} & !$pad{13} & !$pad{10};\n");
  &qcode("$pad{9}.ar = !$pad{1};\n");
  &qcode("$pad{9}.ck = !$pad{6};\n");
  &qcode("$pad{9}.d = $pad{7} & $pad{13} # $pad{15} & !$pad{13} & $pad{10} # $pad{9} & !$pad{13} & !$pad{10};\n");
  &qcode("$pad{11}.ar = !$pad{1};\n");
  &qcode("$pad{11}.ck = !$pad{6};\n");
  &qcode("$pad{11}.d = $pad{9} & $pad{13} # $pad{14} & !$pad{13} & $pad{10} # $pad{11} & !$pad{13} & !$pad{10};\n");
  &qcode("$pad{12} = !$pad{11};\n") if defined $pad{12};
}
$hidden{'sn74179'} = 0;

sub sn74180 {
  &qcode("$pad{5} = (!$pad{3} & !$pad{4}) # !($pad{3}&$pad{4})&($pad{8} \$ $pad{9} \$ $pad{10} \$ $pad{11} \$ $pad{12} \$ $pad{13} \$ $pad{1} \$ $pad{2} \$ $pad{3});\n") if defined $pad{5};
  &qcode("$pad{6} = (!$pad{3} & !$pad{4}) # !($pad{3}&$pad{4})&($pad{8} \$ $pad{9} \$ $pad{10} \$ $pad{11} \$ $pad{12} \$ $pad{13} \$ $pad{1} \$ $pad{2} \$ $pad{4});\n") if defined $pad{6};
}
$hidden{'sn74180'} = 0;

# 4 BitALU 
# [$m,$s0,$s1,$s2,$s3]:
#	00000: A-1		10000: !A
#	00001: (AB)-1		10001: !(AB)
#	00010: (A!B)-1		10010: !A#B
#	00011: -1		10011: 1
#	00100: A+(A#!B) 	10100: !(A#B)
#	00101: AB+(A#!B) 	10101: !B
#	00110: A-B-1		10110: !(A$B)
#	00111: A#!B		10111: A#!B
#	01000: A+(A#B)		11000: (!A)B
#	01001: A+B		11001: A$B
#	01010: A!B+(A#B) 	11010: B
#	01011: A#B		11011: A#B
#	01100: A+A		11100: 0
#	01101: AB+A		11101: A(!B)
#	01110: A!B+A		11110: AB
#	01111: A		11111: A
# $ci in adds 1 to results when $m is 0.
sub sn74181 {
  local($a0, $a1, $a2, $a3) = ($pad{2}, $pad{23}, $pad{21}, $pad{19});
  local($b0, $b1, $b2, $b3) = ($pad{1}, $pad{22}, $pad{20}, $pad{18});
  local($f0, $f1, $f2, $f3) = ($pad{9}, $pad{10}, $pad{11}, $pad{13});
  local($s0, $s1, $s2, $s3) = ($pad{6}, $pad{ 5}, $pad{ 4}, $pad{ 3});
  local($m,  $ci, $co) = ($pad{8}, $pad{7}, $pad{16});
  local($g_, $p_, $eq) = ($pad{17}, $pad{15}, $pad{14});
  # The A=B output needs all the function outputs.
  $f0 = &gnext unless defined $f0;
  $f1 = &gnext unless defined $f1;
  $f2 = &gnext unless defined $f2;
  $f3 = &gnext unless defined $f3;
  local($l0, $l1, $l2, $l3);
  local($r0, $r1, $r2, $r3);
  $l0 = "!($a0&$b0&$s3 # $a0&!$b0&$s2)";
  $l1 = "!($a1&$b1&$s3 # $a1&!$b1&$s2)";
  $l2 = "!($a2&$b2&$s3 # $a2&!$b2&$s2)";
  $l3 = "!($a3&$b3&$s3 # $a3&!$b3&$s2)";
  $r0 = "!($a0 # $b0&$s0 # !$b0&$s1)";
  $r1 = "!($a1 # $b1&$s0 # !$b1&$s1)";
  $r2 = "!($a2 # $b2&$s0 # !$b2&$s1)";
  $r3 = "!($a3 # $b3&$s0 # !$b3&$s1)";
  &qcode("$f0 = $l0 \$ $r0 \$ !(!$m&$ci);\n");
  &qcode("$f1 = $l1 \$ $r1 \$ !(!$m&$r0 # !$m&$ci&$l0);\n");
  &qcode("$f2 = $l2 \$ $r2 \$ !(!$m&$r1 # !$m&$r0&$l1 # !$m&$ci&$l0&$l1);\n");
  &qcode("$f3 = $l3 \$ $r3 \$ !(!$m&$r2 # !$m&$r1&$l2 # !$m&$r0&$l1&$l2 # !$m&$ci&$l0&$l1&$l2);\n");
  $g_ = &gnext unless defined $g_; # ... and the carry needs this.
  &qcode("$eq = $f0&$f1&$f2&$f3;\n");
  &qcode("$p_ = !($l0&$l1&$l2&$l3);\n");
  &qcode("$g_ = !($r0&$l1&$l2&$l3 # $r1&$l2&$l3 # $r2&$l3 # $r3);\n");
  &qcode("$co = $l0&$l1&$l2&$l3&$ci # !$g_;\n");
}
$hidden{'sn74181'} = 0;

# Look-ahead Carry Generators
sub sn74182 {
  local($cx, $cy, $cz)  = ($pad{12}, $pad{11}, $pad{9});
  local($x, $y)  = ($pad{7}, $pad{10});
  local($x0, $x1, $x2, $x3) = ($pad{4}, $pad{2}, $pad{15}, $pad{6});
  local($y0, $y1, $y2, $y3) = ($pad{3}, $pad{1}, $pad{14}, $pad{5});
  local($c0) = ($pad{13});
  # The carries are active high, but the rest is active low.
  $cx = &gnext unless defined $cx;
  $cy = &gnext unless defined $cy;
# Do these get faster if flattened?
  &qcode("$cx = !($y0 & ($x0 # !$c0));\n");
  &qcode("$cy = !($y1 & ($x1 # !$cx));\n");
  &qcode("$cz = !($y2 & ($x2 # !$cy));\n");
  &qcode("$y = $y3 & ($x3 # $y2) & ($x3 # $x2 # $y1) & ($x3 # $x2 # $x1 # $y0);\n");
  &qcode("$x = $x3 # $x2 # $x1 # $x0;\n");
}
$hidden{'sn74182'} = 0;

# Pin 2 is a chip select and pin 3 is a write enable, both active low.
# The outputs are the complement of what was written.
sub sn74189 {
  $oc{$pad{5}} = 1 if defined $pad{5};
  ($ra1, $rb1, $rc1, $rd1, $re1, $rf1, $rg1, $rh1)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{5};
  ($ri1, $rj1, $rk1, $rl1, $rm1, $rn1, $ro1, $rp1)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{5};
  print "node $ra1, $rb1, $rc1, $rd1, $re1, $rf1, $rg1, $rh1;\r\n"
    if defined $pad{5};
  print "node $ri1, $rj1, $rk1, $rl1, $rm1, $rn1, $ro1, $rp1;\r\n"
    if defined $pad{5};
  &ocassign($pad{5}, "!$pad{2}&$pad{3}&($pad{1}&$pad{15}&$pad{14}&$pad{13}&$rp1   #!$pad{1}&$pad{15}&$pad{14}&$pad{13}&$ro1   #$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rn1   #!$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rm1   #$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rl1   #!$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rk1   #$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$rj1   #!$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$ri1   #$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rh1   #!$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rg1   #$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$rf1   #!$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$re1   #$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rd1   #!$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rc1   #$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$rb1   #!$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$ra1)") if defined $pad{5};
  $oc{$pad{7}} = 1 if defined $pad{7};
  ($ra2, $rb2, $rc2, $rd2, $re2, $rf2, $rg2, $rh2)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{7};
  ($ri2, $rj2, $rk2, $rl2, $rm2, $rn2, $ro2, $rp2)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{7};
  print "node $ra2, $rb2, $rc2, $rd2, $re2, $rf2, $rg2, $rh2;\r\n"
    if defined $pad{7};
  print "node $ri2, $rj2, $rk2, $rl2, $rm2, $rn2, $ro2, $rp2;\r\n"
    if defined $pad{7};
  &ocassign($pad{7}, "!$pad{2}&$pad{3}&($pad{1}&$pad{15}&$pad{14}&$pad{13}&$rp2   #!$pad{1}&$pad{15}&$pad{14}&$pad{13}&$ro2   #$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rn2   #!$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rm2   #$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rl2   #!$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rk2   #$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$rj2   #!$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$ri2   #$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rh2   #!$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rg2   #$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$rf2   #!$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$re2   #$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rd2   #!$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rc2   #$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$rb2   #!$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$ra2)") if defined $pad{7};
  $oc{$pad{9}} = 1 if defined $pad{9};
  ($ra3, $rb3, $rc3, $rd3, $re3, $rf3, $rg3, $rh3)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{9};
  ($ri3, $rj3, $rk3, $rl3, $rm3, $rn3, $ro3, $rp3)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{9};
  print "node $ra3, $rb3, $rc3, $rd3, $re3, $rf3, $rg3, $rh3;\r\n"
    if defined $pad{9};
  print "node $ri3, $rj3, $rk3, $rl3, $rm3, $rn3, $ro3, $rp3;\r\n"
    if defined $pad{9};
  &ocassign($pad{9}, "!$pad{2}&$pad{3}&($pad{1}&$pad{15}&$pad{14}&$pad{13}&$rp3   #!$pad{1}&$pad{15}&$pad{14}&$pad{13}&$ro3   #$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rn3   #!$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rm3   #$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rl3   #!$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rk3   #$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$rj3   #!$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$ri3   #$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rh3   #!$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rg3   #$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$rf3   #!$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$re3   #$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rd3   #!$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rc3   #$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$rb3   #!$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$ra3)") if defined $pad{9};
  $oc{$pad{11}} = 1 if defined $pad{11};
  ($ra4, $rb4, $rc4, $rd4, $re4, $rf4, $rg4, $rh4)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{11};
  ($ri4, $rj4, $rk4, $rl4, $rm4, $rn4, $ro4, $rp4)
    = (&gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext, &gnext)
      if defined $pad{11};
  print "node $ra4, $rb4, $rc4, $rd4, $re4, $rf4, $rg4, $rh4;\r\n"
    if defined $pad{11};
  print "node $ri4, $rj4, $rk4, $rl4, $rm4, $rn4, $ro4, $rp4;\r\n"
    if defined $pad{11};
  &ocassign($pad{11}, "!$pad{2}&$pad{3}&($pad{1}&$pad{15}&$pad{14}&$pad{13}&$rp4   #!$pad{1}&$pad{15}&$pad{14}&$pad{13}&$ro4   #$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rn4   #!$pad{1}&!$pad{15}&$pad{14}&$pad{13}&$rm4   #$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rl4   #!$pad{1}&$pad{15}&!$pad{14}&$pad{13}&$rk4   #$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$rj4   #!$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&$ri4   #$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rh4   #!$pad{1}&$pad{15}&$pad{14}&!$pad{13}&$rg4   #$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$rf4   #!$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&$re4   #$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rd4   #!$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&$rc4   #$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$rb4   #!$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&$ra4)") if defined $pad{11};
  &qcode("$ra1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$ra1.le = !$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$ra2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$ra2.le = !$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$ra3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$ra3.le = !$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$ra4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$ra4.le = !$pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rb1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rb1.le = $pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rb2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rb2.le = $pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rb3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rb3.le = $pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rb4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rb4.le = $pad{1}&!$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rc1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rc1.le = !$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rc2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rc2.le = !$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rc3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rc3.le = !$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rc4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rc4.le = !$pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rd1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rd1.le = $pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rd2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rd2.le = $pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rd3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rd3.le = $pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rd4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rd4.le = $pad{1}&$pad{15}&!$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$re1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$re1.le = !$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$re2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$re2.le = !$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$re3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$re3.le = !$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$re4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$re4.le = !$pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rf1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rf1.le = $pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rf2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rf2.le = $pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rf3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rf3.le = $pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rf4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rf4.le = $pad{1}&!$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rg1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rg1.le = !$pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rg2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rg2.le = !$pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rg3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rg3.le = !$pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rg4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rg4.le = !$pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rh1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rh1.le = $pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rh2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rh2.le = $pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rh3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rh3.le = $pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rh4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rh4.le = $pad{1}&$pad{15}&$pad{14}&!$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$ri1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$ri1.le = !$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$ri2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$ri2.le = !$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$ri3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$ri3.le = !$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$ri4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$ri4.le = !$pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rj1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rj1.le = $pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rj2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rj2.le = $pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rj3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rj3.le = $pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rj4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rj4.le = $pad{1}&!$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rk1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rk1.le = !$pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rk2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rk2.le = !$pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rk3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rk3.le = !$pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rk4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rk4.le = !$pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rl1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rl1.le = $pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rl2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rl2.le = $pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rl3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rl3.le = $pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rl4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rl4.le = $pad{1}&$pad{15}&!$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rm1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rm1.le = !$pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rm2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rm2.le = !$pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rm3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rm3.le = !$pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rm4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rm4.le = !$pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rn1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rn1.le = $pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rn2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rn2.le = $pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rn3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rn3.le = $pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rn4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rn4.le = $pad{1}&!$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$ro1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$ro1.le = !$pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$ro2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$ro2.le = !$pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$ro3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$ro3.le = !$pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$ro4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$ro4.le = !$pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
  &qcode("$rp1.l = $pad{4};\n") if defined $pad{4};
  &qcode("$rp1.le = $pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{4};
  &qcode("$rp2.l = $pad{6};\n") if defined $pad{6};
  &qcode("$rp2.le = $pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{6};
  &qcode("$rp3.l = $pad{10};\n") if defined $pad{10};
  &qcode("$rp3.le = $pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{10};
  &qcode("$rp4.l = $pad{12};\n") if defined $pad{12};
  &qcode("$rp4.le = $pad{1}&$pad{15}&$pad{14}&$pad{13}&!$pad{2}&!$pad{3};\n") if defined $pad{12};
}
$hidden{"sn74189"} = 0;


# Synchronous 4 Bit Counter
sub sn74191 {
  # We need Qa..Qd even if their pads are NC.
  $pad{3} = &gnext unless defined $pad{3};
  $pad{2} = &gnext unless defined $pad{2};
  $pad{6} = &gnext unless defined $pad{6};
  $pad{7} = &gnext unless defined $pad{7};
  &pinnode($pad{3});
  &pinnode($pad{2});
  &pinnode($pad{6});
  &pinnode($pad{7});
  local($a,  $b,  $c,  $d)  = ($pad{15}, $pad{1}, $pad{10}, $pad{9});
  local($qa, $qb, $qc, $qd) = ($pad{3},  $pad{2}, $pad{6},  $pad{7});
  local($ck, $dn, $e_, $l_) = ($pad{14}, $pad{5}, $pad{4},  $pad{11});
  local($mx, $c_) = ($pad{12}, $pad{13});
  &qcode("$qa.ap =  $a&!$l_;\n");
  &qcode("$qa.ar = !$a&!$l_;\n");
  &qcode("$qa.t  = !$e_;\n");
  &qcode("$qa.ck = $ck;\n");
  &qcode("$qb.ap =  $b&!$l_;\n");
  &qcode("$qb.ar = !$b&!$l_;\n");
  &qcode("$qb.t  = !$e_&!$dn&$qa # !$e_&$dn&!$qa;\n");
  &qcode("$qb.ck = $ck;\n");
  &qcode("$qc.ap =  $c&!$l_;\n");
  &qcode("$qc.ar = !$c&!$l_;\n");
  &qcode("$qc.t  = !$e_&!$dn&$qa&$qb # !$e_&$dn&!$qa&!$qb;\n");
  &qcode("$qc.ck = $ck;\n");
  &qcode("$qd.ap =  $d&!$l_;\n");
  &qcode("$qd.ar = !$d&!$l_;\n");
  &qcode("$qd.t  = !$e_&!$dn&$qa&$qb&$qc # !$e_&$dn&!$qa&!$qb&!$qc;\n");
  &qcode("$qd.ck = $ck;\n");
  $mx = &gnext unless defined $mx;
  &qcode("$mx = $qa&$qb&$qc&$qd&!$dn # !$qa&!$qb&!$qc&!$qd&$dn;\n");
  &qcode("$c_ = !($mx & !$e_ & !$ck);\n");
}
$hidden{"sn74191"} = 0;

sub sn74193 {
  # We need Qa..Qd even if their pads are NC.
  $pad{3} = &gnext unless defined $pad{3};
  $pad{2} = &gnext unless defined $pad{2};
  $pad{6} = &gnext unless defined $pad{6};
  $pad{7} = &gnext unless defined $pad{7};
  &pinnode($pad{3});
  &pinnode($pad{2});
  &pinnode($pad{6});
  &pinnode($pad{7});
  # Bottom bit toggles for either up or down
  &qcode("$pad{3}.ap = !$pad{11}&$pad{15};\n");
  &qcode("$pad{3}.ar = $pad{14} # !$pad{11}&!$pad{15};\n");
  &qcode("$pad{3}.t = 'b'1;\n");
  &qcode("$pad{3}.ck = !(!$pad{4} # !$pad{5});\n");
  &qcode("$pad{2}.ap = !$pad{11}&$pad{1};\n");
  &qcode("$pad{2}.ar = $pad{14} # !$pad{11}&!$pad{1};\n");
  &qcode("$pad{2}.t = 'b'1;\n");
  &qcode("$pad{2}.ck = !(!$pad{4}&!$pad{3} # !$pad{5}&$pad{3});\n");
  &qcode("$pad{6}.ap = !$pad{11}&$pad{10};\n");
  &qcode("$pad{6}.ar = $pad{14} # !$pad{11}&!$pad{10};\n");
  &qcode("$pad{6}.t = 'b'1;\n");
  &qcode("$pad{6}.ck = !(!$pad{4}&!$pad{3}&!$pad{2} # !$pad{5}&$pad{3}&$pad{2});\n");
  &qcode("$pad{7}.ap = !$pad{11}&$pad{9};\n");
  &qcode("$pad{7}.ar = $pad{14} # !$pad{11}&!$pad{9};\n");
  &qcode("$pad{7}.t = 'b'1;\n");
  &qcode("$pad{7}.ck = !(!$pad{4}&!$pad{6}&!$pad{3}&!$pad{2} # !$pad{5}&$pad{6}&$pad{3}&$pad{2});\n");
  # Carry and borrow are low going copies of the up and down clocks.
  &qcode("$pad{12} = !($pad{3}&$pad{2}&$pad{6}&$pad{7}&!$pad{5});\n") if defined $pad{12};
  &qcode("$pad{13} = !(!$pad{3}&!$pad{2}&!$pad{6}&!$pad{7}&!$pad{4});\n") if defined $pad{13};
}
$hidden{'sn74193'} = 0;

# TODO: sn74194

sub sn74195 {
  # We need Qa..Qd even if their pads are NC.
  $pad{12} = &gnext unless defined $pad{12};
  $pad{13} = &gnext unless defined $pad{13};
  $pad{14} = &gnext unless defined $pad{14};
  $pad{15} = &gnext unless defined $pad{15};
  # These are registers.
  &pinnode($pad{12});
  &pinnode($pad{13});
  &pinnode($pad{14});
  &pinnode($pad{15});
  # Now the hair
  &qcode("$pad{12}.ar = !$pad{1};\n");
  &qcode("$pad{12}.ck = $pad{10};\n");
  &qcode("$pad{12}.d = $pad{7}&!$pad{9} # $pad{13}&$pad{9};\n");
  &qcode("$pad{13}.ar = !$pad{1};\n");
  &qcode("$pad{13}.ck = $pad{10};\n");
  &qcode("$pad{13}.d = $pad{6}&!$pad{9} # $pad{14}&$pad{9};\n");
  &qcode("$pad{14}.ar = !$pad{1};\n");
  &qcode("$pad{14}.ck = $pad{10};\n");
  &qcode("$pad{14}.d = $pad{5}&!$pad{9} # $pad{15}&$pad{9};\n");
  &qcode("$pad{15}.ar = !$pad{1};\n");
  &qcode("$pad{15}.ck = $pad{10};\n");
  &qcode("$pad{15}.d = $pad{4}&!$pad{9} # $pad{2}&!$pad{15}&$pad{9} # $pad{3}&$pad{15}&$pad{9};\n");
  &qcode("$pad{11} = !$pad{12};\n") if defined $pad{11};
}
$hidden{'sn74195'} = 0;

sub sn74197 {
  # We need Q0..Q3 even if their pads are NC.
  $pad{5}  = &gnext unless defined $pad{5};
  $pad{9}  = &gnext unless defined $pad{9};
  $pad{2}  = &gnext unless defined $pad{2};
  $pad{12} = &gnext unless defined $pad{12};
  local($q0, $q1, $q2, $q3) = ($pad{5}, $pad{9},  $pad{2},  $pad{12});
  local($p0, $p1, $p2, $p3) = ($pad{4}, $pad{10}, $pad{3},  $pad{11});
  local($c0, $c1, $r_, $l_) = ($pad{8}, $pad{6},  $pad{13}, $pad{1});
  &pinnode($q0);
  &pinnode($q1);
  &pinnode($q2);
  &pinnode($q3);
  &qcode("$q0.ap = !$l_ & $r_ & $p0;\n");
  &qcode("$q0.ar = !$r_ # !$l_ & !$p0;\n");
  &qcode("$q0.d  = !$q0;\n");
  &qcode("$q0.ck = !$c0;\n");
  &qcode("$q1.ap = !$l_ & $r_ & $p1;\n");
  &qcode("$q1.ar = !$r_ # !$l_ & !$p1;\n");
  &qcode("$q1.d  = !$q1;\n");
  &qcode("$q1.ck = !$c1;\n");
  &qcode("$q2.ap = !$l_ & $r_ & $p2;\n");
  &qcode("$q2.ar = !$r_ # !$l_ & !$p2;\n");
  &qcode("$q2.d  = !$q2;\n");
  &qcode("$q2.ck = !$q1;\n");
  &qcode("$q3.ap = !$l_ & $r_ & $p3;\n");
  &qcode("$q3.ar = !$r_ # !$l_ & !$p3;\n");
  &qcode("$q3.d  = !$q3;\n");
  &qcode("$q3.ck = !$q2;\n");
}
$hidden{'sn74197'} = 0;

sub sn74240 {
  &triassign($pad{18}, "!$pad{2}", "!$pad{1}") if defined $pad{18};
  &triassign($pad{16}, "!$pad{4}", "!$pad{1}") if defined $pad{16};
  &triassign($pad{14}, "!$pad{6}", "!$pad{1}") if defined $pad{14};
  &triassign($pad{12}, "!$pad{8}", "!$pad{1}") if defined $pad{12};
  &triassign($pad{9}, "!$pad{11}", "!$pad{19}") if defined $pad{9};
  &triassign($pad{7}, "!$pad{13}", "!$pad{19}") if defined $pad{7};
  &triassign($pad{5}, "!$pad{15}", "!$pad{19}") if defined $pad{5};
  &triassign($pad{3}, "!$pad{17}", "!$pad{19}") if defined $pad{3};
}
$hidden{'sn74240'} = 0;

sub sn74244 {
  &triassign($pad{18}, "$pad{2}", "!$pad{1}") if defined $pad{18};
  &triassign($pad{16}, "$pad{4}", "!$pad{1}") if defined $pad{16};
  &triassign($pad{14}, "$pad{6}", "!$pad{1}") if defined $pad{14};
  &triassign($pad{12}, "$pad{8}", "!$pad{1}") if defined $pad{12};
  &triassign($pad{9}, "$pad{11}", "!$pad{19}") if defined $pad{9};
  &triassign($pad{7}, "$pad{13}", "!$pad{19}") if defined $pad{7};
  &triassign($pad{5}, "$pad{15}", "!$pad{19}") if defined $pad{5};
  &triassign($pad{3}, "$pad{17}", "!$pad{19}") if defined $pad{3};
}
$hidden{'sn74244'} = 0;

# Quad 2:1 MUX with tristate outputs.
sub sn74257 {
  &triassign($pad{4}, "$pad{1}&$pad{3} # !$pad{1}&$pad{2}", "!$pad{15}") if defined $pad{4};
  &triassign($pad{7}, "$pad{1}&$pad{6} # !$pad{1}&$pad{5}", "!$pad{15}") if defined $pad{7};
  &triassign($pad{9}, "$pad{1}&$pad{10} # !$pad{1}&$pad{11}", "!$pad{15}") if defined $pad{9};
  &triassign($pad{12}, "$pad{1}&$pad{13} # !$pad{1}&$pad{14}", "!$pad{15}") if defined $pad{12};
}
$hidden{'sn74257'} = 0;

# Quad 2:1 inverting MUX with tristate outputs.
sub sn74258 {
  &triassign($pad{4}, "$pad{1}&!$pad{3} # !$pad{1}&!$pad{2}", "!$pad{15}") if defined $pad{4};
  &triassign($pad{7}, "$pad{1}&!$pad{6} # !$pad{1}&!$pad{5}", "!$pad{15}") if defined $pad{7};
  &triassign($pad{9}, "$pad{1}&!$pad{10} # !$pad{1}&!$pad{11}", "!$pad{15}") if defined $pad{9};
  &triassign($pad{12}, "$pad{1}&!$pad{13} # !$pad{1}&!$pad{14}", "!$pad{15}") if defined $pad{12};
}
$hidden{'sn74258'} = 0;

# TODO: sn74260

# Quad X-NOR with OC Outputs.
sub sn74266 {
  $oc{$pad{3}}  = 1 if defined $pad{3};
  $oc{$pad{4}}  = 1 if defined $pad{4};
  $oc{$pad{10}} = 1 if defined $pad{10};
  $oc{$pad{11}} = 1 if defined $pad{11};
  &ocassign($pad{3},  "$pad{1} \$ $pad{2}") if defined $pad{3};
  &ocassign($pad{4},  "$pad{5} \$ $pad{6}") if defined $pad{4};
  &ocassign($pad{10}, "$pad{8} \$ $pad{9}") if defined $pad{10};
  &ocassign($pad{11}, "$pad{12} \$ $pad{13}") if defined $pad{11};
}
$hidden{'sn74266'} = 0;

# TODO: sn74280
# sn74287 is a ROM
# sn74288 is a ROM

sub sn74367 {
  $oc{$pad{3}} = 1 if defined $pad{3};
  $oc{$pad{5}} = 1 if defined $pad{5};
  $oc{$pad{7}} = 1 if defined $pad{7};
  $oc{$pad{9}} = 1 if defined $pad{9};
  $oc{$pad{11}} = 1 if defined $pad{11};
  $oc{$pad{13}} = 1 if defined $pad{13};
  &ocassign($pad{3}, "!$pad{1}&!$pad{2}") if defined $pad{3};
  &ocassign($pad{5}, "!$pad{1}&!$pad{4}") if defined $pad{5};
  &ocassign($pad{7}, "!$pad{1}&!$pad{6}") if defined $pad{7};
  &ocassign($pad{9}, "!$pad{1}&!$pad{10}") if defined $pad{9};
  &ocassign($pad{11}, "!$pad{15}&!$pad{12}") if defined $pad{11};
  &ocassign($pad{13}, "!$pad{15}&!$pad{14}") if defined $pad{13};
}
$hidden{'sn74367'} = 0;

sub sn74368 {
  $oc{$pad{3}} = 1 if defined $pad{3};
  $oc{$pad{5}} = 1 if defined $pad{5};
  $oc{$pad{7}} = 1 if defined $pad{7};
  $oc{$pad{9}} = 1 if defined $pad{9};
  $oc{$pad{11}} = 1 if defined $pad{11};
  $oc{$pad{13}} = 1 if defined $pad{13};
  &ocassign($pad{3}, "!$pad{1}&$pad{2}") if defined $pad{3};
  &ocassign($pad{5}, "!$pad{1}&$pad{4}") if defined $pad{5};
  &ocassign($pad{7}, "!$pad{1}&$pad{6}") if defined $pad{7};
  &ocassign($pad{9}, "!$pad{1}&$pad{10}") if defined $pad{9};
  &ocassign($pad{11}, "!$pad{15}&$pad{12}") if defined $pad{11};
  &ocassign($pad{13}, "!$pad{15}&$pad{14}") if defined $pad{13};
}
$hidden{'sn74368'} = 0;

# Dual 4 Bit Counters with Clear
sub sn74393 {
  # Note: Negative going clock transition!
  local($qa, $qb, $qc, $qd) = ($pad{3}, $pad{4}, $pad{5}, $pad{6});
  local($ck, $cl) = ($pad{1}, $pad{2});
  $qa  = &gnext unless defined $qa;
  $qb  = &gnext unless defined $qb;
  $qc  = &gnext unless defined $qc;
  &pinnode($qa);
  &pinnode($qc);
  &pinnode($qb);
  &pinnode($qd) if defined $qd;
  qcode("$qa.t  = 'b'1;\n");
  qcode("$qa.ck = !$ck;\n");
  qcode("$qa.ar = $cl;\n");
  qcode("$qb.t  = 'b'1;\n");
  qcode("$qb.ck = !$qa;\n");
  qcode("$qb.ar = $cl;\n");
  qcode("$qc.t  = 'b'1;\n");
  qcode("$qc.ck = !$qb;\n");
  qcode("$qc.ar = $cl;\n");
  if (defined $qd) {
    qcode("$qd.t  = 'b'1;\n");
    qcode("$qd.ck = !$qc;\n");
    qcode("$qd.ar = $cl;\n");
  }
  ($qa, $qb, $qc, $qd) = ($pad{11}, $pad{10}, $pad{9}, $pad{8});
  ($ck, $cl) = ($pad{13}, $pad{12});
  $qa  = &gnext unless defined $qa;
  $qb  = &gnext unless defined $qb;
  $qc  = &gnext unless defined $qc;
  &pinnode($qa);
  &pinnode($qc);
  &pinnode($qb);
  &pinnode($qd) if defined $qd;
  qcode("$qa.t  = 'b'1;\n");
  qcode("$qa.ck = !$ck;\n");
  qcode("$qa.ar = $cl;\n");
  qcode("$qb.t  = 'b'1;\n");
  qcode("$qb.ck = !$qa;\n");
  qcode("$qb.ar = $cl;\n");
  qcode("$qc.t  = 'b'1;\n");
  qcode("$qc.ck = !$qb;\n");
  qcode("$qc.ar = $cl;\n");
  if (defined $qd) {
    qcode("$qd.t  = 'b'1;\n");
    qcode("$qd.ck = !$qc;\n");
    qcode("$qd.ar = $cl;\n");
  }
}
$hidden{'sn74393'} = 0;

# 10 bit latch (positive edge)
# These are actually preposterously rare.  Even more so than
# the dec8202.
# BUGBUG: These latches have output enables, which is currently
# not allowed by cupl2v.pl!
sub sn74821 {
  if (defined $pad{23}) {
    &pinnode($pad{23});
    &qcode("$pad{23}.d = !$pad{2};\n");
warn "!oe is $pad{1}\n";
    &qcode("$pad{23}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{23}.ck = $pad{13};\n");
  }
  if (defined $pad{22}) {
    &pinnode($pad{22});
    &qcode("$pad{22}.d = !$pad{3};\n");
    &qcode("$pad{22}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{22}.ck = $pad{13};\n");
  }
  if (defined $pad{21}) {
    &pinnode($pad{21});
    &qcode("$pad{21}.d = !$pad{4};\n");
    &qcode("$pad{21}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{21}.ck = $pad{13};\n");
  }
  if (defined $pad{20}) {
    &pinnode($pad{20});
    &qcode("$pad{20}.d = !$pad{5};\n");
    &qcode("$pad{20}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{20}.ck = $pad{13};\n");
  }
  if (defined $pad{19}) {
    &pinnode($pad{19});
    &qcode("$pad{19}.d = !$pad{6};\n");
    &qcode("$pad{19}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{19}.ck = $pad{13};\n");
  }
  if (defined $pad{18}) {
    &pinnode($pad{18});
    &qcode("$pad{18}.d = !$pad{7};\n");
    &qcode("$pad{18}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{18}.ck = $pad{13};\n");
  }
  if (defined $pad{17}) {
    &pinnode($pad{17});
    &qcode("$pad{17}.d = !$pad{8};\n");
    &qcode("$pad{17}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{17}.ck = $pad{13};\n");
  }
  if (defined $pad{16}) {
    &pinnode($pad{16});
    &qcode("$pad{16}.d = !$pad{9};\n");
    &qcode("$pad{16}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{16}.ck = $pad{13};\n");
  }
  if (defined $pad{15}) {
    &pinnode($pad{15});
    &qcode("$pad{15}.d = !$pad{10};\n");
    &qcode("$pad{15}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{15}.ck = $pad{13};\n");
  }
  if (defined $pad{14}) {
    &pinnode($pad{14});
    &qcode("$pad{14}.d = !$pad{11};\n");
    &qcode("$pad{14}.oe = !$pad{1};\n") unless $pad{1} eq "'b'0";
    &qcode("$pad{14}.ck = $pad{13};\n");
  }
}
$hidden{'sn74821'} = 0;

# Quad Bus Transceiver.
sub am26s10 {
  # Pin 12 is an active low enable.
  local($pads, $bus, $in, $out);
  foreach $pads ("2,4,3", "7,5,6", "9,11,10", "15,13,14") {
    ($bus, $in, $out) = split(/,/, $pads);
    next unless defined $pad{$bus};
    $oc{$pad{$bus}} = 1;
    &qcode("$pad{$out} = !$pad{$bus};\n") if defined $pad{$out};
    &ocassign($pad{$bus}, "$pad{$in}&!$pad{12}");
  }
}
$hidden{'am26s10'} = 0;

# Quad AND Gate
sub dec3001n {
  &sn7408;
}
$hidden{'dec3001n'} = 0;

# Quad D Flop (with common R).
# AKA mc4015
# This isn't the CMOS 4015, which is a shift register.
sub dec4015 {
  ($q0, $q1, $q2, $q3) = ($pad{6}, $pad{7}, $pad{9}, $pad{10});
  ($d0, $d1, $d2, $d3) = ($pad{2}, $pad{1}, $pad{15}, $pad{14});
  ($s0, $s1, $s2, $s3) = ($pad{4}, $pad{5}, $pad{11}, $pad{12});
  ($ck, $r_) = ($pad{13}, $pad{3});
  if (defined $q0) {
    &pinnode($q0);
    &qcode("$q0.ar = !$r_;\n") if defined $r_;
    &qcode("$q0.ap = !$s0;\n") if defined $s0;
    &qcode("$q0.ck = $ck;\n");
    &qcode("$q0.d  = $d0;\n");
  }
  if (defined $q1) {
    &pinnode($q1);
    &qcode("$q1.ar = !$r_;\n") if defined $r_;
    &qcode("$q1.ap = !$s1;\n") if defined $s1;
    &qcode("$q1.ck = $ck;\n");
    &qcode("$q1.d  = $d1;\n");
  }
  if (defined $q2) {
    &pinnode($q2);
    &qcode("$q2.ar = !$r_;\n") if defined $r_;
    &qcode("$q2.ap = !$s2;\n") if defined $s2;
    &qcode("$q2.ck = $ck;\n");
    &qcode("$q2.d  = $d2;\n");
  }
  if (defined $q3) {
    &pinnode($q3);
    &qcode("$q3.ar = !$r_;\n") if defined $r_;
    &qcode("$q3.ap = !$s3;\n") if defined $s3;
    &qcode("$q3.ck = $ck;\n");
    &qcode("$q3.d  = $d3;\n");
  }
}
$hidden{'dec4015'} = 0;

# 10 bit latch (negative edge)
sub dec8202 {
  if (defined $pad{22}) {
    &pinnode($pad{22});
    &qcode("$pad{22}.d = !$pad{2};\n");
    &qcode("$pad{22}.ck = !$pad{1};\n");
    &qcode("$pad{22}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{21}) {
    &pinnode($pad{21});
    &qcode("$pad{21}.d = !$pad{3};\n");
    &qcode("$pad{21}.ck = !$pad{1};\n");
    &qcode("$pad{21}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{20}) {
    &pinnode($pad{20});
    &qcode("$pad{20}.d = !$pad{4};\n");
    &qcode("$pad{20}.ck = !$pad{1};\n");
    &qcode("$pad{20}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{19}) {
    &pinnode($pad{19});
    &qcode("$pad{19}.d = !$pad{5};\n");
    &qcode("$pad{19}.ck = !$pad{1};\n");
    &qcode("$pad{19}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{18}) {
    &pinnode($pad{18});
    &qcode("$pad{18}.d = !$pad{6};\n");
    &qcode("$pad{18}.ck = !$pad{1};\n");
    &qcode("$pad{18}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{17}) {
    &pinnode($pad{17});
    &qcode("$pad{17}.d = !$pad{7};\n");
    &qcode("$pad{17}.ck = !$pad{1};\n");
    &qcode("$pad{17}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{16}) {
    &pinnode($pad{16});
    &qcode("$pad{16}.d = !$pad{8};\n");
    &qcode("$pad{16}.ck = !$pad{1};\n");
    &qcode("$pad{16}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{15}) {
    &pinnode($pad{15});
    &qcode("$pad{15}.d = !$pad{9};\n");
    &qcode("$pad{15}.ck = !$pad{1};\n");
    &qcode("$pad{15}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{14}) {
    &pinnode($pad{14});
    &qcode("$pad{14}.d = !$pad{10};\n");
    &qcode("$pad{14}.ck = !$pad{1};\n");
    &qcode("$pad{14}.ar = !$pad{23};\n") if defined $pad{23};
  }
  if (defined $pad{13}) {
    &pinnode($pad{13});
    &qcode("$pad{13}.d = !$pad{11};\n");
    &qcode("$pad{13}.ck = !$pad{1};\n");
    &qcode("$pad{13}.ar = !$pad{23};\n") if defined $pad{23};
  }
}
$hidden{'dec8202'} = 0;

# Similar to dec8235, except that $pad{9} low inhibits $pad{7} low,
# and "s0" inputs do not invert.
sub dec8234 {
  $oc{$pad{3}} = 1;
  $oc{$pad{4}} = 1;
  $oc{$pad{12}} = 1;
  $oc{$pad{13}} = 1;
  &ocassign($pad{3}, "$pad{2}&!$pad{9} # $pad{1}&$pad{9}&!$pad{7}") if defined $pad{3};
  &ocassign($pad{4}, "$pad{5}&!$pad{9} # $pad{6}&$pad{9}&!$pad{7}") if defined $pad{4};
  &ocassign($pad{12}, "$pad{11}&!$pad{9} # $pad{10}&$pad{9}&!$pad{7}") if defined $pad{12};
  &ocassign($pad{13}, "$pad{14}&!$pad{9} # $pad{15}&$pad{9}&!$pad{7}") if defined $pad{13};
}
$hidden{'dec8234'} = 0;

sub dec8235 {
  $oc{$pad{3}} = 1;
  $oc{$pad{4}} = 1;
  $oc{$pad{12}} = 1;
  $oc{$pad{13}} = 1;
  &ocassign($pad{3}, "!$pad{2}&!$pad{9} # $pad{1}&!$pad{7}") if defined $pad{3};
  &ocassign($pad{4}, "!$pad{5}&!$pad{9} # $pad{6}&!$pad{7}") if defined $pad{4};
  &ocassign($pad{12}, "!$pad{11}&!$pad{9} # $pad{10}&!$pad{7}") if defined $pad{12};
  &ocassign($pad{13}, "!$pad{14}&!$pad{9} # $pad{15}&!$pad{7}") if defined $pad{13};
}
$hidden{'dec8235'} = 0;

# dec8242 is essentially a 74266.
sub dec8242 {
  $oc{$pad{3}} = 1;
  $oc{$pad{4}} = 1;
  $oc{$pad{10}} = 1;
  $oc{$pad{11}} = 1;
  &ocassign($pad{3}, "$pad{1} \$ $pad{2}") if defined $pad{3};
  &ocassign($pad{4}, "$pad{5} \$ $pad{6}") if defined $pad{4};
  &ocassign($pad{10}, "$pad{8} \$ $pad{9}") if defined $pad{10};
  &ocassign($pad{11}, "$pad{12} \$ $pad{13}") if defined $pad{11};
}
$hidden{'dec8242'} = 0;

sub dec8251 {
  &qcode("!$pad{13} = !$pad{2} & !$pad{1} & !$pad{14} & !$pad{15};\n") if defined $pad{13};
  &qcode("!$pad{12} = !$pad{2} & !$pad{1} & !$pad{14} & $pad{15};\n") if defined $pad{12};
  &qcode("!$pad{11} = !$pad{2} & !$pad{1} & $pad{14} & !$pad{15};\n") if defined $pad{11};
  &qcode("!$pad{10} = !$pad{2} & !$pad{1} & $pad{14} & $pad{15};\n") if defined $pad{10};
  &qcode("!$pad{9} = !$pad{2} & $pad{1} & !$pad{14} & !$pad{15};\n") if defined $pad{9};
  &qcode("!$pad{3} = !$pad{2} & $pad{1} & !$pad{14} & $pad{15};\n") if defined $pad{3};
  &qcode("!$pad{4} = !$pad{2} & $pad{1} & $pad{14} & !$pad{15};\n") if defined $pad{4};
  &qcode("!$pad{5} = !$pad{2} & $pad{1} & $pad{14} & $pad{15};\n") if defined $pad{5};
  &qcode("!$pad{6} = $pad{2} & !$pad{1} & !$pad{14} & !$pad{15};\n") if defined $pad{6};
  &qcode("!$pad{7} = $pad{2} & !$pad{1} & !$pad{14} & $pad{15};\n") if defined $pad{7};
}
$hidden{'dec8251'} = 0;

# Just like dec8235, except that $pad{9} low inhibits $pad{7} low.
sub dec8266 {
  $oc{$pad{3}} = 1;
  $oc{$pad{4}} = 1;
  $oc{$pad{12}} = 1;
  $oc{$pad{13}} = 1;
  &ocassign($pad{3}, "!$pad{2}&!$pad{9} # $pad{1}&$pad{9}&!$pad{7}") if defined $pad{3};
  &ocassign($pad{4}, "!$pad{5}&!$pad{9} # $pad{6}&$pad{9}&!$pad{7}") if defined $pad{4};
  &ocassign($pad{12}, "!$pad{11}&!$pad{9} # $pad{10}&$pad{9}&!$pad{7}") if defined $pad{12};
  &ocassign($pad{13}, "!$pad{14}&!$pad{9} # $pad{15}&$pad{9}&!$pad{7}") if defined $pad{13};
}
$hidden{'dec8266'} = 0;

sub dec9301 {
  &dec8251;
}
$hidden{'dec9301'} = 0;

sub dec8271 {
  &mc8271;
}
$hidden{'dec8271'} = 0;

sub dec23001a1 {
# Bit 0: 10x01 1011x
  $oc{$pad{1}} = 1 if defined $pad{1};
  &qcode("${part}_10x01 = ( $pad{10}&!$pad{11}&!$pad{13}& $pad{14});\n") if defined $pad{1};
  &qcode("${part}_1011x = ( $pad{10}&!$pad{11}& $pad{12}& $pad{13});\n") if defined $pad{1};
  &ocassign($pad{1}, "!$pad{15} & (${part}_10x01#${part}_1011x)") if defined $pad{1};
# Bit 1: 00x10 x1001 0x111 10x01 01101 01110 10011
  $oc{$pad{2}} = 1 if defined $pad{2};
  &qcode("${part}_00x10 = (!$pad{10}&!$pad{11}& $pad{13}&!$pad{14});\n") if defined $pad{2};
  &qcode("${part}_x1001 = ( $pad{11}&!$pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{2};
  &qcode("${part}_0x111 = (!$pad{10}& $pad{12}& $pad{13}& $pad{14});\n") if defined $pad{2};
  &qcode("${part}_01101 = (!$pad{10}& $pad{11}& $pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{2};
  &qcode("${part}_01110 = (!$pad{10}& $pad{11}& $pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{2};
  &qcode("${part}_10011 = ( $pad{10}&!$pad{11}&!$pad{12}& $pad{13}& $pad{14});\n") if defined $pad{2};
  &ocassign($pad{2}, "!$pad{15} & (${part}_00x10#${part}_x1001#${part}_0x111#${part}_10x01#${part}_01101#${part}_01110#${part}_10011)") if defined $pad{2};
# Bit 2: 00010 00100 x1001 100x1
  $oc{$pad{3}} = 1 if defined $pad{3};
  &qcode("${part}_00010 = (!$pad{10}&!$pad{11}&!$pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{3};
  &qcode("${part}_00100 = (!$pad{10}&!$pad{11}& $pad{12}&!$pad{13}&!$pad{14});\n") if defined $pad{3};
  &qcode("${part}_100x1 = ( $pad{10}&!$pad{11}&!$pad{12}& $pad{14});\n") if defined $pad{3};
  &ocassign($pad{3}, "!$pad{15} & (${part}_00010#${part}_00100#${part}_x1001#${part}_100x1)") if defined $pad{3};
# Bit 3: 00100 0111x 10x01 10010
  $oc{$pad{4}} = 1 if defined $pad{4};
  &qcode("${part}_0111x = (!$pad{10}& $pad{11}& $pad{12}& $pad{13});\n") if defined $pad{4};
  &qcode("${part}_10010 = ( $pad{10}&!$pad{11}&!$pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{4};
  &ocassign($pad{4}, "!$pad{15} & (${part}_00100#${part}_0111x#${part}_10x01#${part}_10010)") if defined $pad{4};
# Bit 4: 00x10 00100 01x01 00111
  $oc{$pad{5}} = 1 if defined $pad{5};
  &qcode("${part}_01x01 = (!$pad{10}& $pad{11}&!$pad{13}& $pad{14});\n") if defined $pad{5};
  &qcode("${part}_00111 = (!$pad{10}&!$pad{11}& $pad{12}& $pad{13}& $pad{14});\n") if defined $pad{5};
  &ocassign($pad{5}, "!$pad{15} & (${part}_00x10#${part}_00100#${part}_01x01#${part}_00111)") if defined $pad{5};
# Bit 5: x0010 011x1 01110 100x1
  $oc{$pad{6}} = 1 if defined $pad{6};
  &qcode("${part}_x0010 = (!$pad{11}&!$pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{6};
  &qcode("${part}_011x1 = (!$pad{10}& $pad{11}& $pad{12}& $pad{14});\n") if defined $pad{6};
  &ocassign($pad{6}, "!$pad{15} & (${part}_x0010#${part}_011x1#${part}_01110#${part}_100x1)") if defined $pad{6};
# Bit 6: x0010 100x1
  $oc{$pad{7}} = 1 if defined $pad{7};
  &ocassign($pad{7}, "!$pad{15} & (${part}_x0010#${part}_100x1)") if defined $pad{7};
# Bit 7: 00x10 00100 x0111 10x10 011x1 01110 100x1 10101
  $oc{$pad{9}} = 1 if defined $pad{9};
  &qcode("${part}_x0111 = (!$pad{11}& $pad{12}& $pad{13}& $pad{14});\n") if defined $pad{9};
  &qcode("${part}_10x10 = ( $pad{10}&!$pad{11}& $pad{13}&!$pad{14});\n") if defined $pad{9};
  &qcode("${part}_10101 = ( $pad{10}&!$pad{11}& $pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{9};
  &ocassign($pad{9}, "!$pad{15} & (${part}_00x10#${part}_00100#${part}_x0111#${part}_10x10#${part}_011x1#${part}_01110#${part}_100x1#${part}_10101)") if defined $pad{9};
}
$hidden{'dec23001a1'} = 0;

sub dec23002a1 {
# Bit 0: 001x1 x0110 1111x 100x1 1x010 110x1 1x101 10111
  $oc{$pad{1}} = 1 if defined $pad{1};
  &qcode("${part}_001x1 = (!$pad{10}&!$pad{11}& $pad{12}& $pad{14});\n") if defined $pad{1};
  &qcode("${part}_x0110 = (!$pad{11}& $pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{1};
  &qcode("${part}_1111x = ( $pad{10}& $pad{11}& $pad{12}& $pad{13});\n") if defined $pad{1};
  &qcode("${part}_100x1 = ( $pad{10}&!$pad{11}&!$pad{12}& $pad{14});\n") if defined $pad{1};
  &qcode("${part}_1x010 = ( $pad{10}&!$pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{1};
  &qcode("${part}_110x1 = ( $pad{10}& $pad{11}&!$pad{12}& $pad{14});\n") if defined $pad{1};
  &qcode("${part}_1x101 = ( $pad{10}& $pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{1};
  &qcode("${part}_10111 = ( $pad{10}&!$pad{11}& $pad{12}& $pad{13}& $pad{14});\n") if defined $pad{1};
  &ocassign($pad{1}, "!$pad{15} & (${part}_001x1#${part}_x0110#${part}_1111x#${part}_100x1#${part}_1x010#${part}_110x1#${part}_1x101#${part}_10111)") if defined $pad{1};
# Bit 1: 0001x 1x101 00101 x1001 01010 10001
  $oc{$pad{2}} = 1 if defined $pad{2};
  &qcode("${part}_0001x = (!$pad{10}&!$pad{11}&!$pad{12}& $pad{13});\n") if defined $pad{2};
  &qcode("${part}_00101 = (!$pad{10}&!$pad{11}& $pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{2};
  &qcode("${part}_x1001 = ( $pad{11}&!$pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{2};
  &qcode("${part}_01010 = (!$pad{10}& $pad{11}&!$pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{2};
  &qcode("${part}_10001 = ( $pad{10}&!$pad{11}&!$pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{2};
  &ocassign($pad{2}, "!$pad{15} & (${part}_0001x#${part}_1x101#${part}_00101#${part}_x1001#${part}_01010#${part}_10001)") if defined $pad{2};
# Bit 2: 0001x 1x011 x1001 x1010 10001 10010
  $oc{$pad{3}} = 1 if defined $pad{3};
  &qcode("${part}_1x011 = ( $pad{10}&!$pad{12}& $pad{13}& $pad{14});\n") if defined $pad{3};
  &qcode("${part}_x1010 = ( $pad{11}&!$pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{3};
  &qcode("${part}_10010 = ( $pad{10}&!$pad{11}&!$pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{3};
  &ocassign($pad{3}, "!$pad{15} & (${part}_0001x#${part}_1x011#${part}_x1001#${part}_x1010#${part}_10001#${part}_10010)") if defined $pad{3};
# Bit 3: x0101 010x0 1111x 10001 11x00 1101x
  $oc{$pad{4}} = 1 if defined $pad{4};
  &qcode("${part}_x0101 = (!$pad{11}& $pad{12}&!$pad{13}& $pad{14});\n") if defined $pad{4};
  &qcode("${part}_010x0 = (!$pad{10}& $pad{11}&!$pad{12}&!$pad{14});\n") if defined $pad{4};
  &qcode("${part}_11x00 = ( $pad{10}& $pad{11}&!$pad{13}&!$pad{14});\n") if defined $pad{4};
  &qcode("${part}_1101x = ( $pad{10}& $pad{11}&!$pad{12}& $pad{13});\n") if defined $pad{4};
  &ocassign($pad{4}, "!$pad{15} & (${part}_x0101#${part}_010x0#${part}_1111x#${part}_10001#${part}_11x00#${part}_1101x)") if defined $pad{4};
# Bit 4: 0001x 11x11 001x1 00110 11x10 0100x 01100
  $oc{$pad{5}} = 1 if defined $pad{5};
  &qcode("${part}_11x11 = ( $pad{10}& $pad{11}& $pad{13}& $pad{14});\n") if defined $pad{5};
  &qcode("${part}_00110 = (!$pad{10}&!$pad{11}& $pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{5};
  &qcode("${part}_11x10 = ( $pad{10}& $pad{11}& $pad{13}&!$pad{14});\n") if defined $pad{5};
  &qcode("${part}_0100x = (!$pad{10}& $pad{11}&!$pad{12}&!$pad{13});\n") if defined $pad{5};
  &qcode("${part}_01100 = (!$pad{10}& $pad{11}& $pad{12}&!$pad{13}&!$pad{14});\n") if defined $pad{5};
  &ocassign($pad{5}, "!$pad{15} & (${part}_0001x#${part}_11x11#${part}_001x1#${part}_00110#${part}_11x10#${part}_0100x#${part}_01100)") if defined $pad{5};
# Bit 5: 0001x 1110x 0x100 1x011 10001 1x010 10100
  $oc{$pad{6}} = 1 if defined $pad{6};
  &qcode("${part}_1110x = ( $pad{10}& $pad{11}& $pad{12}&!$pad{13});\n") if defined $pad{6};
  &qcode("${part}_0x100 = (!$pad{10}& $pad{12}&!$pad{13}&!$pad{14});\n") if defined $pad{6};
  &qcode("${part}_10100 = ( $pad{10}&!$pad{11}& $pad{12}&!$pad{13}&!$pad{14});\n") if defined $pad{6};
  &ocassign($pad{6}, "!$pad{15} & (${part}_0001x#${part}_1110x#${part}_0x100#${part}_1x011#${part}_10001#${part}_1x010#${part}_10100)") if defined $pad{6};
# Bit 6: 0001x 1x011 011x1 01110 1x010 10001
  $oc{$pad{7}} = 1 if defined $pad{7};
  &qcode("${part}_011x1 = (!$pad{10}& $pad{11}& $pad{12}& $pad{14});\n") if defined $pad{7};
  &qcode("${part}_01110 = (!$pad{10}& $pad{11}& $pad{12}& $pad{13}&!$pad{14});\n") if defined $pad{7};
  &ocassign($pad{7}, "!$pad{15} & (${part}_0001x#${part}_1x011#${part}_011x1#${part}_01110#${part}_1x010#${part}_10001)") if defined $pad{7};
# Bit 7: 000x1 00x10 1111x 0010x 1110x 1x011 0x111 0110x 1011x 01110 10x01 10100 1x010
  $oc{$pad{9}} = 1 if defined $pad{9};
  &qcode("${part}_000x1 = (!$pad{10}&!$pad{11}&!$pad{12}& $pad{14});\n") if defined $pad{9};
  &qcode("${part}_00x10 = (!$pad{10}&!$pad{11}& $pad{13}&!$pad{14});\n") if defined $pad{9};
  &qcode("${part}_0010x = (!$pad{10}&!$pad{11}& $pad{12}&!$pad{13});\n") if defined $pad{9};
  &qcode("${part}_0x111 = (!$pad{10}& $pad{12}& $pad{13}& $pad{14});\n") if defined $pad{9};
  &qcode("${part}_0110x = (!$pad{10}& $pad{11}& $pad{12}&!$pad{13});\n") if defined $pad{9};
  &qcode("${part}_1011x = ( $pad{10}&!$pad{11}& $pad{12}& $pad{13});\n") if defined $pad{9};
  &qcode("${part}_10x01 = ( $pad{10}&!$pad{11}&!$pad{13}& $pad{14});\n") if defined $pad{9};
  &ocassign($pad{9}, "!$pad{15} & (${part}_000x1#${part}_00x10#${part}_1111x#${part}_0010x#${part}_1110x#${part}_1x011#${part}_0x111#${part}_0110x#${part}_1011x#${part}_01110#${part}_10x01#${part}_10100#${part}_1x010)") if defined $pad{9};
}
$hidden{'dec23002a1'} = 0;

sub mc8266 {
  &qcode("$pad{3} = !(!$pad{2}&!$pad{9} # $pad{1}&$pad{9}&!$pad{7});\n") if defined $pad{3};
  &qcode("$pad{4} = !(!$pad{5}&!$pad{9} # $pad{6}&$pad{9}&!$pad{7});\n") if defined $pad{4};
  &qcode("$pad{12} = !(!$pad{11}&!$pad{9} # $pad{10}&$pad{9}&!$pad{7});\n") if defined $pad{12};
  &qcode("$pad{13} = !(!$pad{14}&!$pad{9} # $pad{15}&$pad{9}&!$pad{7});\n") if defined $pad{13};
}
$hidden{'mc8266'} = 0;

# Note: Negative going clock transition!
sub mc8271 {
  # We need Qa..Qd even if their pads are NC.
  $pad{5} = &gnext unless defined $pad{5};
  $pad{7} = &gnext unless defined $pad{7};
  $pad{9} = &gnext unless defined $pad{9};
  $pad{11} = &gnext unless defined $pad{11};
  &pinnode($pad{5});
  &pinnode($pad{7});
  &pinnode($pad{9});
  &pinnode($pad{11});
  &qcode("$pad{5}.ar = !$pad{1};\n");
  &qcode("$pad{5}.d = $pad{4}&$pad{13} # $pad{3}&$pad{10}&!$pad{13} # $pad{5}&!$pad{10}&!$pad{13};\n");
  &qcode("$pad{5}.ck = !$pad{6};\n");
  &qcode("$pad{7}.ar = !$pad{1};\n");
  &qcode("$pad{7}.d = $pad{5}&$pad{13} # $pad{2}&$pad{10}&!$pad{13} # $pad{7}&!$pad{10}&!$pad{13};\n");
  &qcode("$pad{7}.ck = !$pad{6};\n");
  &qcode("$pad{9}.ar = !$pad{1};\n");
  &qcode("$pad{9}.d = $pad{7}&$pad{13} # $pad{15}&$pad{10}&!$pad{13} # $pad{9}&!$pad{10}&!$pad{13};\n");
  &qcode("$pad{9}.ck = !$pad{6};\n");
  &qcode("$pad{11}.ar = !$pad{1};\n");
  &qcode("$pad{11}.d = $pad{9}&$pad{13} # $pad{14}&$pad{10}&!$pad{13} # $pad{11}&!$pad{10}&!$pad{13};\n");
  &qcode("$pad{11}.ck = !$pad{6};\n");
  &qcode("$pad{12} = !$pad{11};\n") if defined $pad{12};
}
$hidden{'mc8271'} = 0;

sub ds75451n {
  &ocassign($pad{3}, "!($pad{1} & $pad{2})") if defined $pad{3};
  &ocassign($pad{5}, "!($pad{6} & $pad{7})") if defined $pad{5};
}
$hidden{'ds75451n'} = 0;

sub ds75452n {
  &ocassign($pad{3}, "($pad{1} & $pad{2})") if defined $pad{3};
  &ocassign($pad{5}, "($pad{6} & $pad{7})") if defined $pad{5};
}
$hidden{'ds75452n'} = 0;

sub ds8640n {
  &qcode("$pad{3} = !($pad{4} # $pad{5});\n") if defined $pad{3};
  &qcode("$pad{2} = !($pad{6} # $pad{7});\n") if defined $pad{2};
  &qcode("$pad{14} = !($pad{9} # $pad{10});\n") if defined $pad{14};
  &qcode("$pad{13} = !($pad{11} # $pad{12});\n") if defined $pad{13};
}
$hidden{'ds8640n'} = 0;

# Pins 7 and 9 are active low enables.
sub ds8641n {
  if (defined $pad{1}) {
    $oc{$pad{1}} = 1;
    &qcode("$pad{3} = !$pad{1};\n") if defined $pad{3};
    &ocassign($pad{1}, "$pad{2}&!$pad{7}&!$pad{9}");
  }
  if (defined $pad{4}) {
    $oc{$pad{4}} = 1;
    &qcode("$pad{6} = !$pad{4};\n") if defined $pad{6};
    &ocassign($pad{4}, "$pad{5}&!$pad{7}&!$pad{9}");
  }
  if (defined $pad{12}) {
    $oc{$pad{12}} = 1;
    &qcode("$pad{10} = !$pad{12};\n") if defined $pad{10};
    &ocassign($pad{12}, "$pad{11}&!$pad{7}&!$pad{9}");
  }
  if (defined $pad{15}) {
    $oc{$pad{15}} = 1;
    &qcode("$pad{13} = !$pad{15};\n") if defined $pad{13};
    &ocassign($pad{15}, "$pad{14}&!$pad{7}&!$pad{9}");
  }
}
$hidden{'ds8641n'} = 0;

# 10 bit latch (negative edge)
sub n8202 {
  &dec8202;
}
$hidden{'n8202'} = 0;

# n8263 is a quad 3-1 MUX (with common selects).
# The data sheet describes e1, e2, and e3 pinout for 8263,
# but they seem to be an 8264 thing.
sub n8263 {
  local($a0, $a1, $a2, $a3) = ($pad{4}, $pad{1}, $pad{23}, $pad{20});
  local($b0, $b1, $b2, $b3) = ($pad{5}, $pad{2}, $pad{22}, $pad{19});
  local($c0, $c1, $c2, $c3) = ($pad{6}, $pad{3}, $pad{21}, $pad{18});
  local($s0, $s1, $dc) = ($pad{17}, $pad{16}, $pad{15});
  local($f0, $f1, $f2, $f3) = ($pad{10}, $pad{11}, $pad{13}, $pad{14});
# local($e1, $e2, $e3) = ($pad{7}, $pad{8}, $pad{9});
  &qcode("$f0 = $dc \$ ($a0&$s0&$s1 # $b0&!$s0&$s1 # $c0&$s0&!$s1);\n")
    if defined $f0;
  &qcode("$f1 = $dc \$ ($a1&$s0&$s1 # $b1&!$s0&$s1 # $c1&$s0&!$s1);\n")
    if defined $f1;
  &qcode("$f2 = $dc \$ ($a2&$s0&$s1 # $b2&!$s0&$s1 # $c2&$s0&!$s1);\n")
    if defined $f2;
  &qcode("$f3 = $dc \$ ($a3&$s0&$s1 # $b3&!$s0&$s1 # $c3&$s0&!$s1);\n")
    if defined $f3;
}
$hidden{'n8263'} = 0;

# TODO: n8264 is an OC version of n8263.

sub n8815 {
  &qcode("!$pad{6} = $pad{1} # $pad{2} # $pad{4} # $pad{5};\n") if defined $pad{6};
  &qcode("!$pad{8} = $pad{9} # $pad{10} # $pad{12} # $pad{13};\n") if defined $pad{8};
}
$hidden{'n8815'} = 0;

sub ds8837n {
  &qcode("$pad{2} = !$pad{1} & !$pad{7};\n") if defined $pad{2};
  &qcode("$pad{4} = !$pad{3} & !$pad{7};\n") if defined $pad{4};
  &qcode("$pad{6} = !$pad{5} & !$pad{7};\n") if defined $pad{6};
  &qcode("$pad{10} = !$pad{11} & !$pad{9};\n") if defined $pad{10};
  &qcode("$pad{12} = !$pad{13} & !$pad{9};\n") if defined $pad{12};
  &qcode("$pad{14} = !$pad{15} & !$pad{9};\n") if defined $pad{14};
}
$hidden{'ds8837n'} = 0;

# Looks like the ds8641 to me.
sub ds8838 {
  &ds8641n;
}
$hidden{'ds8838'} = 0;
sub ds8838n {
  &ds8641n;
}
$hidden{'ds8838n'} = 0;

sub ds8881 {
  &ocassign($pad{1}, "$pad{2} & $pad{3}") if defined $pad{1};
  &ocassign($pad{4}, "$pad{5} & $pad{6}") if defined $pad{4};
  &ocassign($pad{10}, "$pad{8} & $pad{9}") if defined $pad{10};
  &ocassign($pad{13}, "$pad{11} & $pad{12}") if defined $pad{13};
}
$hidden{'ds8881'} = 0;

# TODO: dec8881

sub ds8881n {
  &ds8881;
}
$hidden{'ds8881n'} = 0;

sub n8881n {
  &ds8881;
}
$hidden{'n8881n'} = 0;

sub sp314 {
  &qcode("!$pad{3} = $pad{4} # $pad{5} # $pad{6} # $pad{9} # $pad{10} # $pad{11} # $pad{12};\n");
}
$hidden{'sp314'} = 0;

sub sp314n {
  &sp314;
}
$hidden{'sp314n'} = 0;

sub sp380 {
  &qcode("!$pad{3} = $pad{4} # $pad{5};\n") if defined $pad{3};
  &qcode("!$pad{2} = $pad{6} # $pad{7};\n") if defined $pad{2};
  &qcode("!$pad{14} = $pad{9} # $pad{10};\n") if defined $pad{14};
  &qcode("!$pad{13} = $pad{11} # $pad{12};\n") if defined $pad{13};
}
$hidden{'sp380'} = 0;

sub sp380n {
  &sp380;
}
$hidden{'sp380n'} = 0;

# TODO: dec6380n

sub sp384 {
  &qcode("$pad{3} = $pad{4} # $pad{5};\n") if defined $pad{3};
  &qcode("$pad{2} = $pad{6} # $pad{7};\n") if defined $pad{2};
  &qcode("$pad{14} = $pad{9} # $pad{10};\n") if defined $pad{14};
  &qcode("$pad{13} = $pad{11} # $pad{12};\n") if defined $pad{13};
}
$hidden{'sp384'} = 0;

sub sp384n {
  &sp384;
}
$hidden{'sp384n'} = 0;

#
# Experimental section for dec-m module descriptions.
#
sub g792 {
  # The power connector has no logic function.
}
$hidden{'g792'} = 0;

sub g826 {
}

sub m101 {
  &qcode("$pad{'b1'} = !($pad{'a1'} & $pad{'c1'});\n") if defined $pad{'b1'};
  &qcode("$pad{'e1'} = !($pad{'d1'} & $pad{'c1'});\n") if defined $pad{'e1'};
  &qcode("$pad{'h1'} = !($pad{'f1'} & $pad{'c1'});\n") if defined $pad{'h1'};
  &qcode("$pad{'k1'} = !($pad{'j1'} & $pad{'c1'});\n") if defined $pad{'k1'};
  &qcode("$pad{'m1'} = !($pad{'l1'} & $pad{'c1'});\n") if defined $pad{'m1'};
  &qcode("$pad{'p1'} = !($pad{'n1'} & $pad{'c1'});\n") if defined $pad{'p1'};
  &qcode("$pad{'s1'} = !($pad{'r1'} & $pad{'c1'});\n") if defined $pad{'s1'};
  &qcode("$pad{'u1'} = !($pad{'v1'} & $pad{'c1'});\n") if defined $pad{'u1'};
  &qcode("$pad{'f2'} = !($pad{'e2'} & $pad{'c1'});\n") if defined $pad{'f2'};
  &qcode("$pad{'j2'} = !($pad{'h2'} & $pad{'c1'});\n") if defined $pad{'j2'};
  &qcode("$pad{'l2'} = !($pad{'k2'} & $pad{'c1'});\n") if defined $pad{'l2'};
  &qcode("$pad{'n2'} = !($pad{'m2'} & $pad{'c1'});\n") if defined $pad{'n2'};
  &qcode("$pad{'r2'} = !($pad{'p2'} & $pad{'c1'});\n") if defined $pad{'r2'};
  &qcode("$pad{'t2'} = !($pad{'s2'} & $pad{'c1'});\n") if defined $pad{'t2'};
  &qcode("$pad{'v2'} = !($pad{'u2'} & $pad{'c1'});\n") if defined $pad{'v2'};
}
$hidden{'m101'} = 0;

sub m103 {
  $pad{'v2'} = &gnext unless defined $pad{'v2'};
  &qcode("$pad{'v2'} = ($pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'} & $pad{'j2'} & $pad{'k2'} & $pad{'l2'} & $pad{'n2'}) # !$pad{'u2'};\n");
  &qcode("$pad{'a1'} =  ($pad{'v2'} & $pad{'p2'});\n") if defined $pad{'a1'};
  &qcode("$pad{'b1'} = !($pad{'v2'} & $pad{'p2'});\n") if defined $pad{'b1'};
  &qcode("$pad{'c1'} =  ($pad{'v2'} & $pad{'r2'});\n") if defined $pad{'c1'};
  &qcode("$pad{'d1'} = !($pad{'v2'} & $pad{'r2'});\n") if defined $pad{'d1'};
  &qcode("$pad{'e1'} =  ($pad{'v2'} & $pad{'s2'});\n") if defined $pad{'e1'};
  &qcode("$pad{'f1'} = !($pad{'v2'} & $pad{'s2'});\n") if defined $pad{'f1'};
  &qcode("$pad{'k1'} = !($pad{'h1'} & $pad{'j1'});\n") if defined $pad{'k1'};
  &qcode("$pad{'n1'} = !($pad{'l1'} & $pad{'m1'});\n") if defined $pad{'n1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m103'} = 0;

sub m111 {
  &qcode("$pad{'b1'} = !$pad{'a1'};\n") if defined $pad{'b1'};
  &qcode("$pad{'e1'} = !$pad{'d1'};\n") if defined $pad{'e1'};
  &qcode("$pad{'h1'} = !$pad{'f1'};\n") if defined $pad{'h1'};
  &qcode("$pad{'k1'} = !$pad{'j1'};\n") if defined $pad{'k1'};
  &qcode("$pad{'m1'} = !$pad{'l1'};\n") if defined $pad{'m1'};
  &qcode("$pad{'p1'} = !$pad{'n1'};\n") if defined $pad{'p1'};
  &qcode("$pad{'s1'} = !$pad{'r1'};\n") if defined $pad{'s1'};
  &qcode("$pad{'u1'} = !$pad{'v1'};\n") if defined $pad{'u1'};
  &qcode("$pad{'d2'} = !$pad{'c1'};\n") if defined $pad{'d2'};
  &qcode("$pad{'f2'} = !$pad{'e2'};\n") if defined $pad{'f2'};
  &qcode("$pad{'j2'} = !$pad{'h2'};\n") if defined $pad{'j2'};
  &qcode("$pad{'l2'} = !$pad{'k2'};\n") if defined $pad{'l2'};
  &qcode("$pad{'n2'} = !$pad{'m2'};\n") if defined $pad{'n2'};
  &qcode("$pad{'r2'} = !$pad{'p2'};\n") if defined $pad{'r2'};
  &qcode("$pad{'t2'} = !$pad{'s2'};\n") if defined $pad{'t2'};
  &qcode("$pad{'v2'} = !$pad{'u2'};\n") if defined $pad{'v2'};
}
$hidden{'m111'} = 0;

sub m113 {
  &qcode("$pad{'c1'} = !($pad{'a1'} & $pad{'b1'});\n") if defined $pad{'c1'};
  &qcode("$pad{'f1'} = !($pad{'d1'} & $pad{'e1'});\n") if defined $pad{'f1'};
  &qcode("$pad{'f2'} = !($pad{'d2'} & $pad{'e2'});\n") if defined $pad{'f2'};
  &qcode("$pad{'k1'} = !($pad{'h1'} & $pad{'j1'});\n") if defined $pad{'k1'};
  &qcode("$pad{'k2'} = !($pad{'h2'} & $pad{'j2'});\n") if defined $pad{'k2'};
  &qcode("$pad{'n1'} = !($pad{'l1'} & $pad{'m1'});\n") if defined $pad{'n1'};
  &qcode("$pad{'n2'} = !($pad{'l2'} & $pad{'m2'});\n") if defined $pad{'n2'};
  &qcode("$pad{'s1'} = !($pad{'p1'} & $pad{'r1'});\n") if defined $pad{'s1'};
  &qcode("$pad{'s2'} = !($pad{'p2'} & $pad{'r2'});\n") if defined $pad{'s2'};
  &qcode("$pad{'v2'} = !($pad{'t2'} & $pad{'u2'});\n") if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m113'} = 0;

sub m115 {
  &qcode("$pad{'d1'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'});\n")
	if defined $pad{'d1'};
  &qcode("$pad{'j1'} = !($pad{'e1'} & $pad{'f1'} & $pad{'h1'});\n")
	if defined $pad{'j1'};
  &qcode("$pad{'n1'} = !($pad{'k1'} & $pad{'l1'} & $pad{'m1'});\n")
	if defined $pad{'n1'};
  &qcode("$pad{'u1'} = !($pad{'p1'} & $pad{'r1'} & $pad{'s1'});\n")
	if defined $pad{'u1'};
  &qcode("$pad{'h2'} = !($pad{'d2'} & $pad{'e2'} & $pad{'f2'});\n")
	if defined $pad{'h2'};
  &qcode("$pad{'m2'} = !($pad{'j2'} & $pad{'k2'} & $pad{'l2'});\n")
	if defined $pad{'m2'};
  &qcode("$pad{'s2'} = !($pad{'n2'} & $pad{'p2'} & $pad{'r2'});\n")
	if defined $pad{'s2'};
  &qcode("$pad{'v1'} = !($pad{'t2'} & $pad{'u2'} & $pad{'v2'});\n")
	if defined $pad{'v1'};
}
$hidden{'m115'} = 0;

sub m117 {
  &qcode("$pad{'e1'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'} & $pad{'d1'});\n") if defined $pad{'e1'};
  &qcode("$pad{'l1'} = !($pad{'f1'} & $pad{'h1'} & $pad{'j1'} & $pad{'k1'});\n") if defined $pad{'l1'};
  &qcode("$pad{'s1'} = !($pad{'m1'} & $pad{'n1'} & $pad{'p1'} & $pad{'r1'});\n") if defined $pad{'s1'};
  &qcode("$pad{'j2'} = !($pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'});\n") if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'k2'} & $pad{'l2'} & $pad{'m2'} & $pad{'n2'});\n") if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'r2'} & $pad{'s2'} & $pad{'t2'} & $pad{'u2'});\n") if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m117'} = 0;

sub m119 {
  &qcode("$pad{'j2'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'} & $pad{'d1'} & $pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'});\n") if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'f1'} & $pad{'h1'} & $pad{'j1'} & $pad{'k1'} & $pad{'k2'} & $pad{'l2'} & $pad{'m2'} & $pad{'n2'});\n") if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'m1'} & $pad{'n1'} & $pad{'p1'} & $pad{'r1'} & $pad{'r2'} & $pad{'s2'} & $pad{'t2'} & $pad{'u2'});\n") if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m119'} = 0;

sub m121 {
  &qcode("$pad{'e1'} = !($pad{'a1'}&$pad{'b1'} # $pad{'c1'}&$pad{'d1'});\n")
    if defined $pad{'e1'};
  &qcode("$pad{'l1'} = !($pad{'f1'}&$pad{'h1'} # $pad{'j1'}&$pad{'k1'});\n")
    if defined $pad{'l1'};
  &qcode("$pad{'s1'} = !($pad{'m1'}&$pad{'n1'} # $pad{'p1'}&$pad{'r1'});\n")
    if defined $pad{'s1'};
  &qcode("$pad{'j2'} = !($pad{'d2'}&$pad{'e2'} # $pad{'f2'}&$pad{'h2'});\n")
    if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'k2'}&$pad{'l2'} # $pad{'m2'}&$pad{'n2'});\n")
    if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'r2'}&$pad{'s2'} # $pad{'t2'}&$pad{'u2'});\n")
    if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m121'} = 0;

sub m160 {
  # And-or-invert gates
  &qcode("$pad{'r1'} = !($pad{'a1'}&$pad{'b1'}&$pad{'c1'}&$pad{'d1'}" .
         " # $pad{'e1'}&$pad{'f1'}" .
         " # $pad{'h1'}&$pad{'j1'}" .
         " # $pad{'l1'}&$pad{'k1'}" .
         " # $pad{'m1'}&$pad{'n1'}&$pad{'p1'});\n") if defined $pad{'r1'};
  &qcode("$pad{'t2'} = !($pad{'d2'}&$pad{'e2'}&$pad{'f2'}&$pad{'h2'}" .
         " # $pad{'j2'}&$pad{'k2'}" .
         " # $pad{'l2'}&$pad{'m2'}" .
         " # $pad{'n2'}&$pad{'p2'}&$pad{'r2'}&$pad{'s2'});\n") if defined $pad{'t2'};
  &qcode("$pad{'v2'} = !($pad{'s1'}&$pad{'u1'}" .
         " # $pad{'v1'}&$pad{'u2'});\n") if defined $pad{'v2'};
}
$hidden{'m160'} = 0;

sub m161 {
  # Outputs 8 and 9 ignore the two middle bits.
  $pad{'d2'} = &gnext unless defined $pad{'d2'};
  $pad{'e2'} = &gnext unless defined $pad{'e2'};
  $pad{'j2'} = &gnext unless defined $pad{'j2'};
  $pad{'n2'} = &gnext unless defined $pad{'n2'};
  $pad{'f2'} = &gnext unless defined $pad{'f2'};
  $pad{'m2'} = &gnext unless defined $pad{'m2'};
  $pad{'h2'} = &gnext unless defined $pad{'h2'};
  $pad{'l2'} = &gnext unless defined $pad{'l2'};
  $pad{'p2'} = &gnext unless defined $pad{'p2'};
  $pad{'r2'} = &gnext unless defined $pad{'r2'};
  &qcode("$pad{'d2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}&!$pad{'v2'}&!$pad{'u2'}&!$pad{'v1'};\n");
  &qcode("$pad{'e2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}&!$pad{'v2'}&!$pad{'u2'}& $pad{'v1'};\n");
  &qcode("$pad{'j2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}&!$pad{'v2'}& $pad{'u2'}&!$pad{'v1'};\n");
  &qcode("$pad{'n2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}&!$pad{'v2'}& $pad{'u2'}& $pad{'v1'};\n");
  &qcode("$pad{'f2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}& $pad{'v2'}&!$pad{'u2'}&!$pad{'v1'};\n");
  &qcode("$pad{'m2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}& $pad{'v2'}&!$pad{'u2'}& $pad{'v1'};\n");
  &qcode("$pad{'h2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}& $pad{'v2'}& $pad{'u2'}&!$pad{'v1'};\n");
  &qcode("$pad{'l2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}&!$pad{'u1'}& $pad{'v2'}& $pad{'u2'}& $pad{'v1'};\n");
  &qcode("$pad{'p2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}& $pad{'u1'}&!$pad{'v1'};\n");
  &qcode("$pad{'r2'} = $pad{'s1'}&$pad{'s2'}&$pad{'t2'}& $pad{'u1'}& $pad{'v1'};\n");
  &qcode("$pad{'d1'} = !$pad{'d2'};\n") if defined $pad{'d1'};
  &qcode("$pad{'e1'} = !$pad{'e2'};\n") if defined $pad{'e1'};
  &qcode("$pad{'j1'} = !$pad{'j2'};\n") if defined $pad{'j1'};
  &qcode("$pad{'n1'} = !$pad{'n2'};\n") if defined $pad{'n1'};
  &qcode("$pad{'f1'} = !$pad{'f2'};\n") if defined $pad{'f1'};
  &qcode("$pad{'m1'} = !$pad{'m2'};\n") if defined $pad{'m1'};
  &qcode("$pad{'h1'} = !$pad{'h2'};\n") if defined $pad{'h1'};
  &qcode("$pad{'l1'} = !$pad{'l2'};\n") if defined $pad{'l1'};
  &qcode("$pad{'p1'} = !$pad{'p2'};\n") if defined $pad{'p1'};
  &qcode("$pad{'r1'} = !$pad{'r2'};\n") if defined $pad{'r1'};
}
$hidden{'m161'} = 0;

# Two 4-bit parity circuits.  They need both the data and its complement.
# K1 and U2 are high for odd parity.  L1 and V2 are the opposite.
sub m162 {
  if (defined $pad{'k1'} || defined $pad{'l1'}) {
    $pad{'k1'} = &gnext unless defined $pad{'k1'};
    &qcode("$pad{'k1'} = " .
           "  $pad{'e1'}&$pad{'b1'}&$pad{'c1'}&$pad{'d1'}" .
           "# $pad{'a1'}&$pad{'f1'}&$pad{'c1'}&$pad{'d1'}" .
           "# $pad{'a1'}&$pad{'b1'}&$pad{'h1'}&$pad{'d1'}" .
           "# $pad{'e1'}&$pad{'f1'}&$pad{'h1'}&$pad{'d1'}" .
           "# $pad{'a1'}&$pad{'b1'}&$pad{'c1'}&$pad{'j1'}" .
           "# $pad{'e1'}&$pad{'f1'}&$pad{'c1'}&$pad{'j1'}" .
           "# $pad{'e1'}&$pad{'b1'}&$pad{'h1'}&$pad{'j1'}" .
           "# $pad{'a1'}&$pad{'f1'}&$pad{'h1'}&$pad{'j1'}" .
           ";\n");
    &qcode("$pad{'l1'} = !$pad{'k1'};\n") if defined $pad{'l1'};
  }
  if (defined $pad{'u2'} || defined $pad{'v2'}) {
    $pad{'u2'} = &gnext unless defined $pad{'u2'};
    &qcode("$pad{'u2'} = " .
           "  $pad{'p2'}&$pad{'l2'}&$pad{'m2'}&$pad{'n2'}" .
           "# $pad{'k2'}&$pad{'r2'}&$pad{'m2'}&$pad{'n2'}" .
           "# $pad{'k2'}&$pad{'l2'}&$pad{'s2'}&$pad{'n2'}" .
           "# $pad{'p2'}&$pad{'r2'}&$pad{'s2'}&$pad{'n2'}" .
           "# $pad{'k2'}&$pad{'l2'}&$pad{'m2'}&$pad{'t2'}" .
           "# $pad{'p2'}&$pad{'r2'}&$pad{'m2'}&$pad{'t2'}" .
           "# $pad{'p2'}&$pad{'l2'}&$pad{'s2'}&$pad{'t2'}" .
           "# $pad{'k2'}&$pad{'r2'}&$pad{'s2'}&$pad{'t2'}" .
           ";\n");
    &qcode("$pad{'v2'} = !$pad{'u2'};\n") if defined $pad{'v2'};
  }
}
$hidden{'m162'} = 0;

# BUGBUG: The m206 can be jumpered to be different from the m216.
# Unfortunately, it isn't detectable at the user interface whether
# the H2 and L1 flops are using A1 or K2 for clear.
sub m206 {
  &m216;
}
$hidden{'m206'} = 0;

# Six J-K Flip-Flops.
# As with the m206, jumpers can change which clear H2 and L1 use.
sub m207 {
  # Note: Negative going clock transition! (It is made of 7473s.)
  $pad{'e1'} = &gnext if defined $pad{'f1'} && !defined $pad{'e1'};
  $pad{'h2'} = &gnext if defined $pad{'j2'} && !defined $pad{'h2'};
  $pad{'l1'} = &gnext if defined $pad{'m1'} && !defined $pad{'l1'};
  $pad{'s1'} = &gnext if defined $pad{'u1'} && !defined $pad{'s1'};
  $pad{'v2'} = &gnext if defined $pad{'v1'} && !defined $pad{'v2'};
  $pad{'p2'} = &gnext if defined $pad{'r2'} && !defined $pad{'p2'};
  if (defined $pad{'e1'}) {
    &pinnode($pad{'e1'});
    &qcode("$pad{'e1'}.j = $pad{'d1'};\n");
    &qcode("$pad{'e1'}.ck = !$pad{'b1'};\n");
    &qcode("$pad{'e1'}.k = $pad{'c1'};\n");
    &qcode("$pad{'e1'}.ar = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'f1'} = !$pad{'e1'};\n") if defined $pad{'f1'};
  }
  if (defined $pad{'h2'}) {
    &pinnode($pad{'h2'});
    &qcode("$pad{'h2'}.j = $pad{'f2'};\n");
    &qcode("$pad{'h2'}.ck = !$pad{'d2'};\n");
    &qcode("$pad{'h2'}.k = $pad{'e2'};\n");
    &qcode("$pad{'h2'}.ar = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'j2'} = !$pad{'h2'};\n") if defined $pad{'j2'};
  }
  if (defined $pad{'l1'}) {
    &pinnode($pad{'l1'});
    &qcode("$pad{'l1'}.j = $pad{'k1'};\n");
    &qcode("$pad{'l1'}.ck = !$pad{'h1'};\n");
    &qcode("$pad{'l1'}.k = $pad{'j1'};\n");
    &qcode("$pad{'l1'}.ar = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'m1'} = !$pad{'l1'};\n") if defined $pad{'m1'};
  }
  if (defined $pad{'s1'}) {
    &pinnode($pad{'s1'});
    &qcode("$pad{'s1'}.j = $pad{'r1'};\n");
    &qcode("$pad{'s1'}.ck = !$pad{'n1'};\n");
    &qcode("$pad{'s1'}.k = $pad{'p1'};\n");
    &qcode("$pad{'s1'}.ar = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'u1'} = !$pad{'s1'};\n") if defined $pad{'u1'};
  }
  if (defined $pad{'v2'}) {
    &pinnode($pad{'v2'});
    &qcode("$pad{'v2'}.j = $pad{'u2'};\n");
    &qcode("$pad{'v2'}.ck = !$pad{'s2'};\n");
    &qcode("$pad{'v2'}.k = $pad{'t2'};\n");
    &qcode("$pad{'v2'}.ar = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'v1'} = !$pad{'v2'};\n") if defined $pad{'v1'};
  }
  if (defined $pad{'p2'}) {
    &pinnode($pad{'p2'});
    &qcode("$pad{'p2'}.j = $pad{'n2'};\n");
    &qcode("$pad{'p2'}.ck = !$pad{'l2'};\n");
    &qcode("$pad{'p2'}.k = $pad{'m2'};\n");
    &qcode("$pad{'p2'}.ar = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'r2'} = !$pad{'p2'};\n") if defined $pad{'r2'};
  }
}
$hidden{'m207'} = 0;

sub m216 {
  if (defined $pad{'f1'} && !defined $pad{'e1'}) {
    &pinnode($pad{'f1'});
    &qcode("$pad{'f1'}.ap = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'f1'}.d = !$pad{'c1'};\n");
    &qcode("$pad{'f1'}.ck = $pad{'b1'};\n");
    &qcode("$pad{'f1'}.ar = !$pad{'d1'};\n") if defined $pad{'d1'};
  } elsif (defined $pad{'e1'}) {
    &pinnode($pad{'e1'});
    &qcode("$pad{'e1'}.ar = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'e1'}.d = $pad{'c1'};\n");
    &qcode("$pad{'e1'}.ck = $pad{'b1'};\n");
    &qcode("$pad{'e1'}.ap = !$pad{'d1'};\n") if defined $pad{'d1'};
    &qcode("$pad{'f1'} = !$pad{'e1'};\n") if defined $pad{'f1'};
  }
  if (defined $pad{'j2'} && !defined $pad{'h2'}) {
    &pinnode($pad{'j2'});
    &qcode("$pad{'j2'}.ap = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'j2'}.d = !$pad{'e2'};\n");
    &qcode("$pad{'j2'}.ck = $pad{'d2'};\n");
    &qcode("$pad{'j2'}.ar = !$pad{'f2'};\n") if defined $pad{'f2'};
  } elsif (defined $pad{'h2'}) {
    &pinnode($pad{'h2'});
    &qcode("$pad{'h2'}.ar = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'h2'}.d = $pad{'e2'};\n");
    &qcode("$pad{'h2'}.ck = $pad{'d2'};\n");
    &qcode("$pad{'h2'}.ap = !$pad{'f2'};\n") if defined $pad{'f2'};
    &qcode("$pad{'j2'} = !$pad{'h2'};\n") if defined $pad{'j2'};
  }
  if (defined $pad{'m1'} && !defined $pad{'l1'}) {
    &pinnode($pad{'m1'});
    &qcode("$pad{'m1'}.ap = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'m1'}.d = !$pad{'j1'};\n");
    &qcode("$pad{'m1'}.ck = $pad{'h1'};\n");
    &qcode("$pad{'m1'}.ar = !$pad{'k1'};\n") if defined $pad{'k1'};
  } elsif (defined $pad{'l1'}) {
    &pinnode($pad{'l1'});
    &qcode("$pad{'l1'}.ar = !$pad{'a1'};\n") if defined $pad{'a1'};
    &qcode("$pad{'l1'}.d = $pad{'j1'};\n");
    &qcode("$pad{'l1'}.ck = $pad{'h1'};\n");
    &qcode("$pad{'l1'}.ap = !$pad{'k1'};\n") if defined $pad{'k1'};
    &qcode("$pad{'m1'} = !$pad{'l1'};\n") if defined $pad{'m1'};
  }
  if (defined $pad{'r2'} && !defined $pad{'p2'}) {
    &pinnode($pad{'r2'});
    &qcode("$pad{'r2'}.ap = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'r2'}.d = !$pad{'m2'};\n");
    &qcode("$pad{'r2'}.ck = $pad{'l2'};\n");
    &qcode("$pad{'r2'}.ar = !$pad{'n2'};\n") if defined $pad{'n2'};
  } elsif (defined $pad{'p2'}) {
    &pinnode($pad{'p2'});
    &qcode("$pad{'p2'}.ar = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'p2'}.d = $pad{'m2'};\n");
    &qcode("$pad{'p2'}.ck = $pad{'l2'};\n");
    &qcode("$pad{'p2'}.ap = !$pad{'n2'};\n") if defined $pad{'n2'};
    &qcode("$pad{'r2'} = !$pad{'p2'};\n") if defined $pad{'r2'};
  }
  if (defined $pad{'u1'} && !defined $pad{'s1'}) {
    &pinnode($pad{'u1'});
    &qcode("$pad{'u1'}.ap = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'u1'}.d = !$pad{'p1'};\n");
    &qcode("$pad{'u1'}.ck = $pad{'n1'};\n");
    &qcode("$pad{'u1'}.ar = !$pad{'r1'};\n") if defined $pad{'r1'};
  } elsif (defined $pad{'s1'}) {
    &pinnode($pad{'s1'});
    &qcode("$pad{'s1'}.ar = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'s1'}.d = $pad{'p1'};\n");
    &qcode("$pad{'s1'}.ck = $pad{'n1'};\n");
    &qcode("$pad{'s1'}.ap = !$pad{'r1'};\n") if defined $pad{'r1'};
    &qcode("$pad{'u1'} = !$pad{'s1'};\n") if defined $pad{'u1'};
  }
  if (defined $pad{'v1'} && !defined $pad{'v2'}) {
    &pinnode($pad{'v1'});
    &qcode("$pad{'v1'}.ap = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'v1'}.d = !$pad{'t2'};\n");
    &qcode("$pad{'v1'}.ck = $pad{'s2'};\n");
    &qcode("$pad{'v1'}.ar = !$pad{'u2'};\n") if defined $pad{'u2'};
  } elsif (defined $pad{'v2'}) {
    &pinnode($pad{'v2'});
    &qcode("$pad{'v2'}.ar = !$pad{'k2'};\n") if defined $pad{'k2'};
    &qcode("$pad{'v2'}.d = $pad{'t2'};\n");
    &qcode("$pad{'v2'}.ck = $pad{'s2'};\n");
    &qcode("$pad{'v2'}.ap = !$pad{'u2'};\n") if defined $pad{'u2'};
    &qcode("$pad{'v1'} = !$pad{'v2'};\n") if defined $pad{'v1'};
  }
}
$hidden{'m216'} = 0;

sub m220 {
  # Get some local nodes
  $t1x = &gnext;
  $t5x = &gnext;
  $t8x = &gnext;
  $t12x = &gnext;
  $t14x = &gnext;
  # KLUDGE: Make a name for aj1 and ak2, if one is lacking.
  if (!defined $pad{'aj1'}) {
    $pad{'aj1'} = $pad{'ae2'}; $pad{'aj1'} =~ s/adder/reg_bus/;
  }
  if (!defined $pad{'ak2'}) {
    $pad{'ak2'} = $pad{'af1'}; $pad{'ak2'} =~ s/adder/reg_bus/;
  }
  # Emit some code
  &qcode("!$pad{'aj1'} = $pad{'ad2'}&$pad{'ac1'} # $pad{'ae1'}&$pad{'ae2'} # $pad{'af1'}&$pad{'af2'} # $pad{'ad1'}&$pad{'ab1'} # $pad{'au2'}&$pad{'aa1'} # $pad{'ah2'}&$pad{'ah1'} # $pad{'bb2'}&!$pad{'ab2'};\n");
  &qcode("!$pad{'ak2'} = $pad{'ah2'}&$pad{'af2'} # $pad{'af1'}&$pad{'ae1'} # $pad{'ae2'}&$pad{'ad2'} # $pad{'ad1'}&$pad{'ac1'} # $pad{'as1'}&$pad{'aa1'} # $pad{'aj2'}&$pad{'ah1'} # $pad{'af1'}&!$pad{'ab2'};\n");
  # KLUDGE: Make a name for am2 and al2, if it is missing.
  if (!defined $pad{'am2'}) {
    $pad{'am2'} = $pad{'am1'}; $pad{'am2'} =~ s/_l$//;
    &pinnode($pad{'am2'});
  }
  if (!defined $pad{'al2'}) {
    $pad{'al2'} = $pad{'al1'}; $pad{'al2'} =~ s/_l$//;
    &pinnode($pad{'al2'});
  }
  # KLUDGE: Make a name for ap1 and an1, if it is missing.
  if (!defined $pad{'ap1'}) {
    $pad{'ap1'} = $pad{'ar2'}; $pad{'ap1'} =~ s/_l$//;
    &pinnode($pad{'ap1'});
  }
  if (!defined $pad{'an1'}) {
    $pad{'an1'} = $pad{'ap2'}; $pad{'an1'} =~ s/_l$//;
    &pinnode($pad{'an1'});
  }
  &qcode("$pad{'am2'}.d = $pad{'aj1'};\n");
  &qcode("$pad{'am2'}.ck = $pad{'ak1'};\n");
  &qcode("$pad{'am1'} = !$pad{'am2'};\n");
  &qcode("$pad{'al2'}.d = $pad{'ak2'};\n");
  &qcode("$pad{'al2'}.ck = $pad{'ak1'};\n");
  &qcode("$pad{'al1'} = !$pad{'al2'};\n");
  &qcode("$pad{'at2'}.d = $pad{'aj1'};\n");
  &qcode("$pad{'at2'}.ck = $pad{'ar1'};\n");
  &qcode("$pad{'au2'} = !$pad{'at2'};\n");
  &qcode("$pad{'as2'}.d = $pad{'ak2'};\n");
  &qcode("$pad{'as2'}.ck = $pad{'ar1'};\n");
  &qcode("$pad{'as1'} = !$pad{'as2'};\n");
  &qcode("$pad{'ap1'}.d = $pad{'aj1'};\n");
  &qcode("$pad{'ap1'}.ck = $pad{'an2'};\n");
  &qcode("$pad{'ar2'} = !$pad{'ap1'};\n");
  &qcode("$pad{'an1'}.d = $pad{'ak2'};\n");
  &qcode("$pad{'an1'}.ck = $pad{'an2'};\n");
  &qcode("$pad{'ap2'} = !$pad{'an1'};\n");
  &qcode("$pad{'ba1'}.d = $pad{'aj1'};\n");
  &qcode("$pad{'ba1'}.ck = $pad{'au1'};\n");
  &qcode("$pad{'bb1'} = !$pad{'ba1'};\n");
  &qcode("$pad{'av1'}.d = $pad{'ak2'};\n");
  &qcode("$pad{'av1'}.ck = $pad{'au1'};\n");
  &qcode("$pad{'av2'} = !$pad{'av1'};\n");
  &qcode("!$t8x = $pad{'be2'} # $pad{'av1'}&$pad{'bh2'} # $pad{'av2'}&$pad{'bj2'} # $pad{'bn2'}&$pad{'bf1'} # $pad{'bc1'}&$pad{'bd2'} # $pad{'bn1'}&$pad{'bf2'} # $pad{'bp2'}&$pad{'bl1'} # $pad{'bm1'}&$pad{'bl2'};\n");
  &qcode("$pad{'af1'} = $pad{'bj1'} \$ $t8x \$ $t14x;\n");
  &qcode("$t1x = $pad{'bj1'}&$t8x # $t8x&$t14x # $pad{'bj1'}&$t14x;\n");
  &qcode("$pad{'ae2'} = $t12x \$ $t5x \$ $t1x;\n");
  &qcode("$pad{'bk2'} = $t1x&$t12x # $t12x&$t5x # $t5x&$t1x;\n");
  &qcode("!$t5x = $pad{'bc1'}&$pad{'be1'} # $pad{'bd1'}&$pad{'bf2'} # $pad{'bm2'}&$pad{'bl1'} # $pad{'bk1'}&$pad{'bl2'} # $pad{'ba1'}&$pad{'bh2'} # $pad{'bb1'}&$pad{'bj2'} # $pad{'bh1'}&$pad{'bf1'};\n");
  &qcode("!$t12x = $pad{'bp1'}&$pad{'am2'} # $pad{'ap1'}&$pad{'bs2'} # $pad{'br1'}&$pad{'bu2'} # $pad{'bs1'}&$pad{'bt2'};\n");
  &qcode("!$t14x = $pad{'br2'}&$pad{'al2'} # $pad{'an1'}&$pad{'bs2'} # $pad{'bv2'}&$pad{'bv1'} # $pad{'bu1'}&$pad{'bt2'};\n");
}
$hidden{'m220'} = 0;

# The Mark Track Decoder generates a pile of logic.
# {} WIP Probably fills most of a CPLD.
sub m228 {
  # We need the internally used outputs even if their pads are NC.
  foreach $pad ('bf2', 'al1', 'ak2', 'am2', 'bu2', 'at2', 'be2', 'bv2',
                'bj2', 'ak1', 'ae2', 'af2', 'ah1', 'aj2', 'bp2', 'bn2',
                'bu1', 'bs2', 'ar2', 'bs1', 'bk2', 'bl2', 'br1', 'an2') {
    $pad{$pad} = &gnext unless defined $pad{$pad};
  }
  #
  # The W shift register.
  local($zero_w_l) = $pad{'bh2'};
  local($zero_state_l) = $pad{'av2'};
  local($w9) = $pad{'bf2'};
  local($w8) = $pad{'al1'};
  local($w7) = $pad{'ak2'};
  local($w6) = $pad{'am2'};
  local($w5) = $pad{'bu2'};
  local($w4) = $pad{'at2'};
  local($w3) = $pad{'be2'};
  local($w2) = $pad{'bv2'};
  local($w1) = $pad{'bj2'};
  local($w1_and_w5) = $pad{'ak1'};
  &pinnode($w9); # W9
  &qcode("$w9.d = $pad{'as2'};\n");
  &qcode("$w9.ck = $pad{'bf1'};\n");
  &qcode("$w9.ar = !$zero_w_l;\n");
  &pinnode($w8); # W8
  &qcode("$w8.d = $w9;\n");
  &qcode("$w8.ck = $pad{'bf1'};\n");
  &qcode("$w8.ar = !$zero_w_l;\n");
  &pinnode($w7); # W7
  &qcode("$w7.d = $w8;\n");
  &qcode("$w7.ck = $pad{'bf1'};\n");
  &qcode("$w7.ar = !$zero_state_l;\n");
  &pinnode($w6); # W6
  &qcode("$w6.d = $w7;\n");
  &qcode("$w6.ck = $pad{'bf1'};\n");
  &qcode("$w6.ar = !$zero_state_l;\n");
  &pinnode($w5); # W5
  &qcode("$w5.d = $w6;\n");
  &qcode("$w5.ck = $pad{'bf1'};\n");
  &qcode("$w5.ar = !$zero_w_l;\n");
  &pinnode($w4); # W4
  &qcode("$w4.d = $w5;\n");
  &qcode("$w4.ck = $pad{'bf1'};\n");
  &qcode("$w4.ar = !$zero_state_l;\n");
  &pinnode($w3); # W3
  &qcode("$w3.d = $w4;\n");
  &qcode("$w3.ck = $pad{'bf1'};\n");
  &qcode("$w3.ar = !$zero_w_l;\n");
  &pinnode($w2); # W2
  &qcode("$w2.d = $w3;\n");
  &qcode("$w2.ck = $pad{'bf1'};\n");
  &qcode("$w2.ar = !$zero_w_l;\n");
  &pinnode($w1); # W1
  # This one isn't a shift stage.  It remembers that W2 has been set.
  &qcode("$w1.d = 'b'1;\n");
  &qcode("$w1.ck = $w2;\n");
  &qcode("$w1.ar = !$zero_w_l;\n");
  &qcode("$w1_and_w5 = $w1 & $w5;\n");
  #
  # W State Decoders are each 8-input AND/NAND pairs.
  local($mk_blk_mk) = $pad{'ae2'};
  local($mk_end) = $pad{'af2'};
  local($mk_data_sync) = $pad{'ah1'};
  local($mk_blk_start) = $pad{'aj2'};
  local($mk_data) = $pad{'bp2'};
  local($sync) = $pad{'bn2'};
  local($mk_blk_end) = $pad{'bu1'};
  local($mk_blk_sync) = $pad{'bs2'};
  &qcode("$mk_blk_mk =     $w1_and_w5& $w3& $w7&!$w2&!$w9& $w8&!$w6&!$w4;\n");
  &qcode("$mk_end =       !$w3&!$w6&!$w4&!$w7& $w8&!$w9& $w1_and_w5& $w2;\n");
  &qcode("$mk_data_sync = !$w3&!$w4& $w6&!$w7& $w8&!$w9& $w1_and_w5& $w2;\n");
  &qcode("$mk_blk_start = !$w3&!$w8& $w6&!$w7&!$w5&!$w9&!$w4& $w1;\n");
  &qcode("$mk_data =      !$w2&!$w3& $w4& $w6&!$w7&!$w8&!$w9& $w1_and_w5;\n");
  &qcode("$sync =     $w3&!$w4&!$w6& $w7&!$w8& $w9& $w1_and_w5& $pad{'bh1'};\n");
  # The drawing really does have w9 twice.
  &qcode("$mk_blk_end  =   $w1& $w4& $w6&!$w7& $w8& $w5& $w9& $w9;\n");
  &qcode("$mk_blk_sync =   $w1& $w2& $w3& $w4&!$w5& $w6&!$w7&!$w8& $w9;\n");
  &qcode("$pad{'af1'} = !$mk_blk_start;\n");
  &qcode("$pad{'ah2'} = !$mk_end;\n");
  &qcode("$pad{'bm2'} = !$sync;\n");
  &qcode("$pad{'aj1'} = !$mk_data_sync;\n");
  &qcode("$pad{'au2'} = !$mk_data;\n");
  &qcode("$pad{'bv1'} = !$mk_blk_end;\n");
  &qcode("$pad{'ad2'} = !$mk_blk_mk;\n");
  &qcode("$pad{'bt2'} = !$mk_blk_sync;\n");
  &qcode("$pad{'au1'} = !$w8 & $w9;\n") if defined $pad{'au1'};
  #
  # The state shift register.
  local($st_idle_in) = $pad{'bd2'};
  local($sh_st) = $pad{'bc1'};
  local($st_blk_mk) = $pad{'ar2'};
  local($st_rev_ck) = $pad{'bs1'};
  local($data) = $pad{'bk2'};
  local($st_final) = $pad{'bl2'};
  local($st_ck) = $pad{'br1'};
  local($st_idle) = $pad{'an2'};
  &pinnode($st_blk_mk);
  &qcode("$st_blk_mk.d  = $st_idle_in;\n");
  &qcode("$st_blk_mk.ck = $sh_st;\n");
  &qcode("$st_blk_mk.ar = !$zero_state_l;\n");
  &pinnode($st_rev_ck);
  &qcode("$st_rev_ck.d  = $st_blk_mk;\n");
  &qcode("$st_rev_ck.ck = $sh_st;\n");
  &qcode("$st_rev_ck.ar = !$zero_state_l;\n");
  &pinnode($data);
  &qcode("$data.d  = $st_rev_ck;\n");
  &qcode("$data.ck = $sh_st;\n");
  &qcode("$data.ar = !$zero_state_l;\n");
  &pinnode($st_final);
  &qcode("$st_final.d  = $data;\n");
  &qcode("$st_final.ck = $sh_st;\n");
  &qcode("$st_final.ar = !$zero_state_l;\n");
  &pinnode($st_ck);
  &qcode("$st_ck.d  = $st_final;\n");
  &qcode("$st_ck.ck = $sh_st;\n");
  &qcode("$st_ck.ar = !$zero_state_l;\n");
  &pinnode($st_idle);
  &qcode("$st_idle.d  = $st_ck;\n");
  &qcode("$st_idle.ck = $sh_st;\n");
  &qcode("$st_idle.ap = !$zero_state_l;\n"); # reset sets idle state
  #
  # Finally, the and-or gate to compute sh_st_out.
  local($sh_st_out) = $pad{'am1'};
  local($shift_i) = $pad{'ap2'};
  local($shift_ck) = $pad{'br2'};
  &qcode("$sh_st_out = !$pad{'an1'} & ($st_idle&$shift_i # $st_blk_mk&$mk_blk_start # $st_rev_ck&$mk_blk_start # $data&$mk_blk_end # $st_final&$mk_blk_end # $st_ck&$shift_ck);\n");
}
$hidden{'m228'} = 0;

sub m310 {}

# Six 4-input NAND gates.  Two inputs of each have pull-ups.
sub m516 {
  &qcode("$pad{'e1'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'} & $pad{'d1'});\n")
    if defined $pad{'e1'};
  &qcode("$pad{'l1'} = !($pad{'f1'} & $pad{'h1'} & $pad{'j1'} & $pad{'k1'});\n")
    if defined $pad{'l1'};
  &qcode("$pad{'s1'} = !($pad{'m1'} & $pad{'n1'} & $pad{'p1'} & $pad{'r1'});\n")
    if defined $pad{'s1'};
  &qcode("$pad{'j2'} = !($pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'});\n")
    if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'k2'} & $pad{'l2'} & $pad{'m2'} & $pad{'n2'});\n")
    if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'r2'} & $pad{'s2'} & $pad{'t2'} & $pad{'u2'});\n")
    if defined $pad{'v2'};
  &pullups('a1', 'f1', 'm1', 'd2', 'k2', 'r2', 'b1', 'h1', 'n1', 'e2', 'l2', 's2');
}
$hidden{'m516'} = 0;

# Six negative level receivers.  -3V is false, and ground is true.
sub m506 {
  &qcode("$pad{'e1'} = !(!$pad{'a1'} & $pad{'b1'} & $pad{'c1'} & $pad{'d1'});\n")
    if defined $pad{'e1'};
  &qcode("$pad{'l1'} = !(!$pad{'f1'} & $pad{'h1'} & $pad{'j1'} & $pad{'k1'});\n")
    if defined $pad{'l1'};
  &qcode("$pad{'s1'} = !(!$pad{'m1'} & $pad{'n1'} & $pad{'p1'} & $pad{'r1'});\n")
    if defined $pad{'s1'};
  &qcode("$pad{'j2'} = !(!$pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'});\n")
    if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !(!$pad{'k2'} & $pad{'l2'} & $pad{'m2'} & $pad{'n2'});\n")
    if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !(!$pad{'r2'} & $pad{'s2'} & $pad{'t2'} & $pad{'u2'});\n")
    if defined $pad{'v2'};
  &pullups('b1', 'h1', 'n1', 'e2', 'l2', 's2');
}
$hidden{'m506'} = 0;

# Take care of module inputs with a pull-up.
sub pullups {
  # BUGBUG: The hard bit of these are modeling the input pull-ups.
  # We cheat here, and pull them up if they are un-named signals.
  # Named signals are made inputs, unless something here drives them.
  foreach $pad (@_) {
    next unless defined $pad{$pad};
    next if $out{$pad{$pad}} || $pad{$pad} =~ /'/;
    if ($pad{$pad} =~ /^n_t_/) {
      &qcode("$pad{$pad} = 'b'1;\n");
    } else {
      $pulledup{$pad{$pad}} = 1;
    }
  }
}

sub m617 {
  &qcode("$pad{'e1'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'} & $pad{'d1'});\n")
    if defined $pad{'e1'};
  &qcode("$pad{'l1'} = !($pad{'f1'} & $pad{'h1'} & $pad{'j1'} & $pad{'k1'});\n")
    if defined $pad{'l1'};
  &qcode("$pad{'s1'} = !($pad{'m1'} & $pad{'n1'} & $pad{'p1'} & $pad{'r1'});\n")
    if defined $pad{'s1'};
  &qcode("$pad{'j2'} = !($pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'});\n")
    if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'k2'} & $pad{'l2'} & $pad{'m2'} & $pad{'n2'});\n")
    if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'r2'} & $pad{'s2'} & $pad{'t2'} & $pad{'u2'});\n")
    if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m617'} = 0;

# Six Pair of Open Collector Bus Drivers
sub m623 {
  &ocassign($pad{'d1'}, "!$pad{'a1'}&!$pad{'c1'}") if defined $pad{'d1'};
  &ocassign($pad{'e1'}, "!$pad{'b1'}&!$pad{'c1'}") if defined $pad{'e1'};
  &ocassign($pad{'k1'}, "!$pad{'f1'}&!$pad{'j1'}") if defined $pad{'k1'};
  &ocassign($pad{'l1'}, "!$pad{'h1'}&!$pad{'j1'}") if defined $pad{'l1'};
  &ocassign($pad{'r1'}, "!$pad{'m1'}&!$pad{'p1'}") if defined $pad{'r1'};
  &ocassign($pad{'s1'}, "!$pad{'n1'}&!$pad{'p1'}") if defined $pad{'s1'};
  &ocassign($pad{'h2'}, "!$pad{'d2'}&!$pad{'f2'}") if defined $pad{'h2'};
  &ocassign($pad{'j2'}, "!$pad{'e2'}&!$pad{'f2'}") if defined $pad{'j2'};
  &ocassign($pad{'n2'}, "!$pad{'k2'}&!$pad{'m2'}") if defined $pad{'n2'};
  &ocassign($pad{'p2'}, "!$pad{'l2'}&!$pad{'m2'}") if defined $pad{'p2'};
  &ocassign($pad{'u2'}, "!$pad{'r2'}&!$pad{'t2'}") if defined $pad{'u2'};
  &ocassign($pad{'v2'}, "!$pad{'s2'}&!$pad{'t2'}") if defined $pad{'v2'};
}
$hidden{'m623'} = 0;

# Six Power 4-input NAND drivers
sub m627 {
  &qcode("$pad{'e1'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'} & $pad{'d1'});\n")
    if defined $pad{'e1'};
  &qcode("$pad{'l1'} = !($pad{'f1'} & $pad{'h1'} & $pad{'j1'} & $pad{'k1'});\n")
    if defined $pad{'l1'};
  &qcode("$pad{'s1'} = !($pad{'m1'} & $pad{'n1'} & $pad{'p1'} & $pad{'r1'});\n")
    if defined $pad{'s1'};
  &qcode("$pad{'j2'} = !($pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'});\n")
    if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'k2'} & $pad{'l2'} & $pad{'m2'} & $pad{'n2'});\n")
    if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'r2'} & $pad{'s2'} & $pad{'t2'} & $pad{'u2'});\n")
    if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m627'} = 0;

sub m660 {
  &qcode("$pad{'d2'} = !($pad{'h2'} & $pad{'j2'});\n") if defined $pad{'d2'};
  &qcode("$pad{'k2'} = !($pad{'n2'} & $pad{'p2'});\n") if defined $pad{'k2'};
  &qcode("$pad{'s2'} = !($pad{'u2'} & $pad{'v2'});\n") if defined $pad{'s2'};
}
$hidden{'m660'} = 0;

# Three positive level drivers, which are 3-input AND gates.
sub m661 {
  &qcode("$pad{'d2'} = $pad{'f2'} & $pad{'h2'} & $pad{'j2'};\n")
    if defined $pad{'d2'};
  &qcode("$pad{'k2'} = $pad{'m2'} & $pad{'n2'} & $pad{'p2'};\n")
    if defined $pad{'k2'};
  &qcode("$pad{'s2'} = $pad{'t2'} & $pad{'u2'} & $pad{'v2'};\n")
    if defined $pad{'s2'};
}
$hidden{'m661'} = 0;

# The same thing for negative levels.  -3V is false, and ground is true.
sub m650 {
  &m661;
}
$hidden{'m650'} = 0;

#
# These were made from the schematics of the modules, by mktemplate.py.
#
sub m129 {
  &chip('sn74h55', 1 => $pad{'h2'}, 2 => $pad{'f2'}, 3 => $pad{'e2'},
    4 => $pad{'d2'}, 8 => $pad{'c1'}, 10 => $pad{'d1'}, 11 => $pad{'e1'},
    12 => $pad{'f1'}, 13 => $pad{'h2'});
  &chip('sn74h55', 1 => $pad{'l2'}, 2 => $pad{'k2'}, 3 => $pad{'j2'},
    4 => $pad{'k1'}, 8 => $pad{'b2'}, 10 => $pad{'b1'}, 11 => $pad{'h1'},
    12 => $pad{'j1'}, 13 => $pad{'l2'});
  &chip('sn74h55', 1 => $pad{'n1'}, 2 => $pad{'p2'}, 3 => $pad{'p1'},
    4 => $pad{'r2'}, 8 => $pad{'l1'}, 10 => $pad{'m2'}, 11 => $pad{'m1'},
    12 => $pad{'n2'}, 13 => $pad{'n1'});
  &chip('sn74h55', 1 => $pad{'v2'}, 2 => $pad{'v1'}, 3 => $pad{'u2'},
    4 => $pad{'u1'}, 8 => $pad{'r1'}, 10 => $pad{'s2'}, 11 => $pad{'s1'},
    12 => $pad{'t2'}, 13 => $pad{'v2'});
}
$hidden{'m129'} = 0;

sub m191 {
  &chip('sn74182', 1 => $pad{'k1'}, 2 => $pad{'l1'}, 3 => $pad{'l2'},
    4 => $pad{'k2'}, 5 => $pad{'j2'}, 6 => $pad{'h2'}, 7 => $pad{'f2'},
    9 => $pad{'d2'}, 10 => $pad{'e2'}, 11 => $pad{'d1'}, 12 => $pad{'e1'},
    13 => $pad{'f1'}, 14 => $pad{'h1'}, 15 => $pad{'j1'});
  &chip('sn74182', 1 => $pad{'u1'}, 2 => $pad{'v1'}, 3 => $pad{'v2'},
    4 => $pad{'u2'}, 5 => $pad{'s2'}, 6 => $pad{'r2'}, 7 => $pad{'p2'},
    9 => $pad{'m2'}, 10 => $pad{'n2'}, 11 => $pad{'m1'}, 12 => $pad{'n1'},
    13 => $pad{'p1'}, 14 => $pad{'r1'}, 15 => $pad{'s1'});
}
$hidden{'m191'} = 0;

sub m202 {
  &chip('sn7472', 2 => $pad{'d2'}, 3 => $pad{'b1'}, 4 => $pad{'c1'},
    5 => $pad{'d1'}, 6 => $pad{'j2'}, 8 => $pad{'a1'}, 9 => $pad{'e2'},
    10 => $pad{'f2'}, 11 => $pad{'h2'}, 12 => $pad{'e1'}, 13 => $pad{'f1'});
  &chip('sn7472', 2 => $pad{'k2'}, 3 => $pad{'j1'}, 4 => $pad{'k1'},
    5 => $pad{'l1'}, 6 => $pad{'p2'}, 8 => $pad{'h1'}, 9 => $pad{'l2'},
    10 => $pad{'m2'}, 11 => $pad{'n2'}, 12 => $pad{'m1'}, 13 => $pad{'n1'});
  &chip('sn7472', 2 => $pad{'r2'}, 3 => $pad{'r1'}, 4 => $pad{'s1'},
    5 => $pad{'u1'}, 6 => $pad{'u2'}, 8 => $pad{'p1'}, 9 => $pad{'s2'},
    10 => $pad{'t2'}, 11 => "'b'1", 12 => $pad{'v1'}, 13 => $pad{'v2'});
}
$hidden{'m202'} = 0;

sub m204 {
  &chip('sn7472', 2 => $pad{'b1'}, 3 => $pad{'h2'}, 4 => $pad{'k2'},
    5 => "'b'1", 6 => $pad{'j2'}, 8 => $pad{'t2'}, 9 => $pad{'k1'},
    10 => "'b'1", 11 => "'b'1", 12 => $pad{'e2'}, 13 => $pad{'e1'});
  &chip('sn7472', 2 => $pad{'b1'}, 3 => "'b'1", 4 => "'b'1", 5 => $pad{'h1'},
    6 => $pad{'l2'}, 8 => $pad{'v2'}, 9 => $pad{'j1'}, 10 => "'b'1",
    11 => "'b'1", 12 => $pad{'c1'}, 13 => $pad{'d1'});
  &chip('sn7472', 2 => $pad{'b1'}, 3 => $pad{'l1'}, 4 => $pad{'m1'},
    5 => "'b'1", 6 => $pad{'f2'}, 8 => $pad{'r2'}, 9 => $pad{'u1'},
    10 => $pad{'s2'}, 11 => "'b'1", 12 => $pad{'n1'}, 13 => $pad{'f1'});
  &chip('sn7472', 2 => $pad{'b1'}, 3 => $pad{'p1'}, 4 => $pad{'r1'},
    5 => $pad{'a1'}, 6 => $pad{'d2'}, 8 => $pad{'n2'}, 9 => $pad{'u2'},
    10 => $pad{'s1'}, 11 => $pad{'v1'}, 12 => $pad{'p2'}, 13 => $pad{'m2'});
}
$hidden{'m204'} = 0;

sub m137 {
  # Same logic as the M117, only faster.
  &m117;
}
$hidden{'m137'} = 0;

sub m126 {
  # Six 2-2 AND-NOR gates (74H50); V1 is a logic-1 source.
  &qcode("$pad{'d1'} = !($pad{'h1'} & $pad{'a1'} # $pad{'b1'} & $pad{'c1'});\n") if defined $pad{'d1'};
  &qcode("$pad{'f1'} = !($pad{'f2'} & $pad{'e2'} # $pad{'d2'} & $pad{'e1'});\n") if defined $pad{'f1'};
  &qcode("$pad{'j2'} = !($pad{'n1'} & $pad{'j1'} # $pad{'k1'} & $pad{'h2'});\n") if defined $pad{'j2'};
  &qcode("$pad{'l2'} = !($pad{'n2'} & $pad{'m2'} # $pad{'m1'} & $pad{'k2'});\n") if defined $pad{'l2'};
  &qcode("$pad{'s1'} = !($pad{'v2'} & $pad{'p2'} # $pad{'p1'} & $pad{'r1'});\n") if defined $pad{'s1'};
  &qcode("$pad{'u1'} = !($pad{'u2'} & $pad{'t2'} # $pad{'r2'} & $pad{'s2'});\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m126'} = 0;

sub m172 {
  # Nine 2-2 AND-NOR gates (74H50) sharing selects C1 (SA) and E1 (SB); V2 is +3V.
  &qcode("$pad{'a1'} = !($pad{'c1'} & $pad{'b1'} # $pad{'e1'} & $pad{'d2'});\n") if defined $pad{'a1'};
  &qcode("$pad{'f1'} = !($pad{'c1'} & $pad{'h1'} # $pad{'e1'} & $pad{'h2'});\n") if defined $pad{'f1'};
  &qcode("$pad{'f2'} = !($pad{'c1'} & $pad{'d1'} # $pad{'e1'} & $pad{'e2'});\n") if defined $pad{'f2'};
  &qcode("$pad{'j1'} = !($pad{'c1'} & $pad{'k1'} # $pad{'e1'} & $pad{'j2'});\n") if defined $pad{'j1'};
  &qcode("$pad{'k2'} = !($pad{'c1'} & $pad{'l1'} # $pad{'e1'} & $pad{'l2'});\n") if defined $pad{'k2'};
  &qcode("$pad{'m1'} = !($pad{'c1'} & $pad{'n1'} # $pad{'e1'} & $pad{'m2'});\n") if defined $pad{'m1'};
  &qcode("$pad{'p2'} = !($pad{'c1'} & $pad{'p1'} # $pad{'e1'} & $pad{'r2'});\n") if defined $pad{'p2'};
  &qcode("$pad{'s1'} = !($pad{'c1'} & $pad{'v1'} # $pad{'e1'} & $pad{'u1'});\n") if defined $pad{'s1'};
  &qcode("$pad{'t2'} = !($pad{'c1'} & $pad{'r1'} # $pad{'e1'} & $pad{'s2'});\n") if defined $pad{'t2'};
  &qcode("$pad{'v2'} = 'b'1;\n") if defined $pad{'v2'};
}
$hidden{'m172'} = 0;

sub m178 {
  # 8x6 data mixer: each bit is a 74H53 + 74H62 AND-OR-invert of SELk & Dk.
  &qcode("$pad{'ad2'} = !($pad{'ad1'} & $pad{'ah1'} #" .
         " $pad{'br1'} & $pad{'ae2'} #" .
         " $pad{'bp2'} & $pad{'af2'} #" .
         " $pad{'af1'} & $pad{'ae1'} #" .
         " $pad{'ah2'} & $pad{'aj1'} #" .
         " $pad{'bu2'} & $pad{'ak1'} #" .
         " $pad{'ab1'} & $pad{'ac1'} #" .
         " $pad{'bv1'} & $pad{'aa1'});\n") if defined $pad{'ad2'};
  &qcode("$pad{'am1'} = !($pad{'ad1'} & $pad{'al2'} #" .
         " $pad{'br1'} & $pad{'am2'} #" .
         " $pad{'bp2'} & $pad{'an2'} #" .
         " $pad{'af1'} & $pad{'ak2'} #" .
         " $pad{'ah2'} & $pad{'ap1'} #" .
         " $pad{'bu2'} & $pad{'ar1'} #" .
         " $pad{'ab1'} & $pad{'aj2'} #" .
         " $pad{'bv1'} & $pad{'al1'});\n") if defined $pad{'am1'};
  &qcode("$pad{'as1'} = !($pad{'ad1'} & $pad{'at2'} #" .
         " $pad{'br1'} & $pad{'au2'} #" .
         " $pad{'bp2'} & $pad{'av2'} #" .
         " $pad{'af1'} & $pad{'as2'} #" .
         " $pad{'ah2'} & $pad{'au1'} #" .
         " $pad{'bu2'} & $pad{'av1'} #" .
         " $pad{'ab1'} & $pad{'ar2'} #" .
         " $pad{'bv1'} & $pad{'ap2'});\n") if defined $pad{'as1'};
  &qcode("$pad{'bd2'} = !($pad{'ad1'} & $pad{'bd1'} #" .
         " $pad{'br1'} & $pad{'be1'} #" .
         " $pad{'bp2'} & $pad{'bf1'} #" .
         " $pad{'af1'} & $pad{'bc1'} #" .
         " $pad{'ah2'} & $pad{'be2'} #" .
         " $pad{'bu2'} & $pad{'bf2'} #" .
         " $pad{'ab1'} & $pad{'bb1'} #" .
         " $pad{'bv1'} & $pad{'ba1'});\n") if defined $pad{'bd2'};
  &qcode("$pad{'bk1'} = !($pad{'ad1'} & $pad{'bj2'} #" .
         " $pad{'br1'} & $pad{'bk2'} #" .
         " $pad{'bp2'} & $pad{'bl2'} #" .
         " $pad{'af1'} & $pad{'bj1'} #" .
         " $pad{'ah2'} & $pad{'bm1'} #" .
         " $pad{'bu2'} & $pad{'bn1'} #" .
         " $pad{'ab1'} & $pad{'bh1'} #" .
         " $pad{'bv1'} & $pad{'bh2'});\n") if defined $pad{'bk1'};
  &qcode("$pad{'bs1'} = !($pad{'ad1'} & $pad{'bs2'} #" .
         " $pad{'br1'} & $pad{'br2'} #" .
         " $pad{'bp2'} & $pad{'bu1'} #" .
         " $pad{'af1'} & $pad{'bp1'} #" .
         " $pad{'ah2'} & $pad{'bt2'} #" .
         " $pad{'bu2'} & $pad{'bv2'} #" .
         " $pad{'ab1'} & $pad{'bn2'} #" .
         " $pad{'bv1'} & $pad{'bm2'});\n") if defined $pad{'bs1'};
}
$hidden{'m178'} = 0;

sub m107 {
  # Device selector (handbook p. 299): the code AND drives AD1; each
  # low-true IOT output is AD1 & IOPt & (BMB 09-11 == k), BMB 11 = 1.
  # The two flags of the data sheet have no pins in dec-m.lbr, so they are left out.
  local($en) = "$pad{'ad2'} & $pad{'ae2'} & $pad{'af2'} & $pad{'ah2'} & $pad{'aj2'} & $pad{'ak2'} & $pad{'bd2'} & $pad{'be2'}";
  if (defined $pad{'ad1'}) {
    &qcode("$pad{'ad1'} = $en;\n");
    $en = $pad{'ad1'};
  }
  local(%iop) = (1 => $pad{'am2'}, 2 => $pad{'an2'}, 4 => $pad{'ap2'});
  local(@bit) = ($pad{'aa1'}, $pad{'ab1'}, $pad{'ac1'});  # BMB 09, 10, 11
  local(%out) = ('bh2' => '1 1', 'bm2' => '2 2', 'bj2' => '3 1', 'bn2' => '3 2',
                 'bs2' => '4 4', 'bk2' => '5 1', 'bt2' => '5 4', 'bp2' => '6 2',
                 'bu2' => '6 4', 'bl2' => '7 1', 'br2' => '7 2', 'bv2' => '7 4');
  foreach $p (sort keys %out) {
    next unless defined $pad{$p};
    local($k, $t) = split(' ', $out{$p});
    local($code) = join(' & ', map { ($k >> (2 - $_)) & 1 ? $bit[$_] : "!$bit[$_]" } 0..2);
    &qcode("$pad{$p} = !($en & $iop{$t} & $code);\n");
  }
  # CLA bus driver: an open-collector NAND of BF2 and AV2.
  &ocassign($pad{'bp1'}, "!$pad{'bf2'} # !$pad{'av2'}") if defined $pad{'bp1'};
}
$hidden{'m107'} = 0;

sub m245half {
  # One M245 register: pads (ds, da, db, dc, dd, clock, shift, load, rd, ao, bo, co, do, do_l).
  local($ds, $da, $db, $dc, $dd, $ck, $sh, $ld, $rd, @q) = @_;
  local($dol) = pop(@q);
  foreach $i (0..3) { $q[$i] = &gnext unless defined $q[$i]; &pinnode($q[$i]); }
  local(@in) = ($da, $db, $dc, $dd);
  local(@from) = ($ds, @q[0..2]);  # shifts right, A toward D
  foreach $i (0..3) {
    &qcode("$q[$i].ar = !$rd;\n");
    &qcode("$q[$i].ck = !$ck;\n");  # loads on the falling edge
    &qcode("$q[$i].d = $ld & $in[$i] # !$ld & $sh & $from[$i] # !$ld & !$sh & $q[$i];\n");
  }
  &qcode("$dol = !$q[3];\n") if defined $dol;
}
$hidden{'m245half'} = 0;

sub m245 {
  # Two 4-bit shift registers (handbook p. 66).  LOAD wins if LOAD and SHIFT
  # are both high; the data sheet leaves that case undefined.
  &m245half(@pad{qw(k2 l2 l1 j1 h1 h2 f1 e2 k1 j2 f2 d2 d1 e1)});
  &m245half(@pad{qw(u2 v2 v1 s1 r1 r2 p1 n2 u1 s2 p2 m2 m1 n1)});
}
$hidden{'m245'} = 0;

sub m734 {
  # I/O bus input multiplexer (handbook p. 319): the code AND gates IOP 1/2/4
  # into strobes AA1/AB1/AC1; a high data bit pulls its bus line low.
  local($sel) = "$pad{'ad2'} & $pad{'ae2'} & $pad{'af2'} & $pad{'ah2'} & $pad{'aj2'} & $pad{'ak2'}";
  local(@s) = ("$sel & $pad{'am2'}", "$sel & $pad{'an2'}", "$sel & $pad{'ap2'}");
  foreach $i (0..2) {
    local($p) = ('aa1', 'ab1', 'ac1')[$i];
    if (defined $pad{$p}) { &qcode("$pad{$p} = $s[$i];\n"); $s[$i] = $pad{$p}; }
  }
  local(@a) = qw(af1 ah1 aj1 ak1 al1 am1 an1 ap1 ar1 as1 au1 av1);
  local(@b) = qw(ad1 ae1 ar2 as2 at2 au2 av2 bd2 be2 bf2 bu1 bv1);
  local(@c) = qw(bh2 bj2 bk2 bl2 bm2 bn2 bp2 br2 bs2 bt2 bu2 bv2);
  local(@o) = qw(ba1 bb1 bc1 bd1 be1 bf1 bh1 bj1 bk1 bl1 bm1 bn1);
  foreach $i (0..11) {
    next unless defined $pad{$o[$i]};
    &ocassign($pad{$o[$i]}, "$s[0] & $pad{$a[$i]} # $s[1] & $pad{$b[$i]} # $s[2] & $pad{$c[$i]}");
  }
  &qcode("$pad{'al2'} = 'b'1;\n") if defined $pad{'al2'};
}
$hidden{'m734'} = 0;

sub m190 {
  # PROVISIONAL.  4-bit arithmetic element: a 74181 with A, B and O registers
  # (FPP12A user's manual, 5.7 and 6.1.2).  No module print was found; pins are
  # from how the FPP12A drawings use it, and data is active low as in Table 6-1.
  #   A register: A3-A0 L in on J1 K1 J2 N1, loaded on the rising edge of the
  #     strobe U1 L (assumed), complemented when P1 is high; S1 is its MSB, high true.
  #   B register: B3-B0 L in on H2 H1 F2 E2, clock K2 (rising edge assumed),
  #     D2 L shifts toward the LSB with L2 (high true) into the MSB; F1 is its LSB, high true.
  #   O register: loads the 74181 F outputs on T2 (rising edge assumed); L1 L
  #     shifts toward the MSB with V2 into the LSB; R2 M1 S2 U2 are O3-O0, low true.
  #   S0-S3 on B1 C1 D1 E1, M (inhibit carry) on V1, carry in A1, carry out N2,
  #   G L on M2, P L on P2, A=B on B2.  R1 is tied to +3V on the FPP12A; unused here.
  local(@ain) = @pad{qw(n1 j2 k1 j1)};
  local(@bin) = @pad{qw(e2 f2 h1 h2)};
  local(@o) = @pad{qw(u2 s2 m1 r2)};
  local(@a, @b, @f, %out);
  foreach $i (0..3) {
    ($a[$i], $b[$i], $f[$i]) = (&gnext, &gnext, &gnext);
    $o[$i] = &gnext unless defined $o[$i];
    &pinnode($a[$i]); &pinnode($b[$i]); &pinnode($o[$i]);
  }
  foreach $i (0..3) {
    &qcode("$a[$i].ck = $pad{'u1'};\n");
    &qcode("$a[$i].d = $ain[$i] \$ $pad{'p1'};\n");
    local($bnext) = $i == 3 ? "!$pad{'l2'}" : $b[$i + 1];
    &qcode("$b[$i].ck = $pad{'k2'};\n");
    &qcode("$b[$i].d = $pad{'d2'} & $bin[$i] # !$pad{'d2'} & $bnext;\n");
    local($onext) = $i == 0 ? $pad{'v2'} : $o[$i - 1];
    &qcode("$o[$i].ck = $pad{'t2'};\n");
    &qcode("$o[$i].d = $pad{'l1'} & $f[$i] # !$pad{'l1'} & $onext;\n");
  }
  # The 74181 model writes these outputs unconditionally.
  foreach $p ('n2', 'm2', 'p2', 'b2') { $out{$p} = defined $pad{$p} ? $pad{$p} : &gnext; }
  &qcode("$pad{'s1'} = !$a[3];\n") if defined $pad{'s1'};
  &qcode("$pad{'f1'} = !$b[0];\n") if defined $pad{'f1'};
  &chip('sn74181', 2 => $a[0], 23 => $a[1], 21 => $a[2], 19 => $a[3],
    1 => $b[0], 22 => $b[1], 20 => $b[2], 18 => $b[3],
    9 => $f[0], 10 => $f[1], 11 => $f[2], 13 => $f[3],
    6 => $pad{'b1'}, 5 => $pad{'c1'}, 4 => $pad{'d1'}, 3 => $pad{'e1'},
    8 => $pad{'v1'}, 7 => $pad{'a1'}, 16 => $out{'n2'},
    17 => $out{'m2'}, 15 => $out{'p2'}, 14 => $out{'b2'});
}
$hidden{'m190'} = 0;

sub m112 {
  &qcode("$pad{'c1'} = !($pad{'b1'} # $pad{'a1'});\n") if defined $pad{'c1'};
  &qcode("$pad{'f1'} = !($pad{'d1'} # $pad{'e1'});\n") if defined $pad{'f1'};
  &qcode("$pad{'f2'} = !($pad{'e2'} # $pad{'d2'});\n") if defined $pad{'f2'};
  &qcode("$pad{'k1'} = !($pad{'j1'} # $pad{'h1'});\n") if defined $pad{'k1'};
  &qcode("$pad{'k2'} = !($pad{'j2'} # $pad{'h2'});\n") if defined $pad{'k2'};
  &qcode("$pad{'n1'} = !($pad{'m1'} # $pad{'l1'});\n") if defined $pad{'n1'};
  &qcode("$pad{'n2'} = !($pad{'m2'} # $pad{'l2'});\n") if defined $pad{'n2'};
  &qcode("$pad{'s1'} = !($pad{'r1'} # $pad{'p1'});\n") if defined $pad{'s1'};
  &qcode("$pad{'s2'} = !($pad{'r2'} # $pad{'p2'});\n") if defined $pad{'s2'};
  &qcode("$pad{'v2'} = !($pad{'u2'} # $pad{'t2'});\n") if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m112'} = 0;

sub m127 {
  &qcode("$pad{'j2'} = !($pad{'a1'} & $pad{'b1'}" .
         " # $pad{'c1'} & $pad{'d1'}" .
         " # $pad{'e1'} & $pad{'f2'} & $pad{'h2'}" .
         " # $pad{'d2'} & $pad{'e2'});\n") if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'f1'} & $pad{'h1'}" .
         " # $pad{'k2'} & $pad{'l2'}" .
         " # $pad{'l1'} & $pad{'m2'} & $pad{'n2'}" .
         " # $pad{'j1'} & $pad{'k1'});\n") if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'m1'} & $pad{'n1'}" .
         " # $pad{'r2'} & $pad{'s2'}" .
         " # $pad{'s1'} & $pad{'t2'} & $pad{'u2'}" .
         " # $pad{'p1'} & $pad{'r1'});\n") if defined $pad{'v2'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m127'} = 0;

sub m133 {
  &qcode("$pad{'c1'} = !($pad{'a1'} & $pad{'b1'});\n") if defined $pad{'c1'};
  &qcode("$pad{'f1'} = !($pad{'d1'} & $pad{'e1'});\n") if defined $pad{'f1'};
  &qcode("$pad{'f2'} = !($pad{'d2'} & $pad{'e2'});\n") if defined $pad{'f2'};
  &qcode("$pad{'k1'} = !($pad{'h1'} & $pad{'j1'});\n") if defined $pad{'k1'};
  &qcode("$pad{'k2'} = !($pad{'h2'} & $pad{'j2'});\n") if defined $pad{'k2'};
  &qcode("$pad{'n1'} = !($pad{'l1'} & $pad{'m1'});\n") if defined $pad{'n1'};
  &qcode("$pad{'n2'} = !($pad{'l2'} & $pad{'m2'});\n") if defined $pad{'n2'};
  &qcode("$pad{'s1'} = !($pad{'p1'} & $pad{'r1'});\n") if defined $pad{'s1'};
  &qcode("$pad{'s2'} = !($pad{'p2'} & $pad{'r2'});\n") if defined $pad{'s2'};
  &qcode("$pad{'v2'} = !($pad{'t2'} & $pad{'u2'});\n") if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m133'} = 0;

sub m135 {
  &qcode("$pad{'d1'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'});\n") if defined $pad{'d1'};
  &qcode("$pad{'h2'} = !($pad{'d2'} & $pad{'e2'} & $pad{'f2'});\n") if defined $pad{'h2'};
  &qcode("$pad{'j1'} = !($pad{'e1'} & $pad{'f1'} & $pad{'h1'});\n") if defined $pad{'j1'};
  &qcode("$pad{'m2'} = !($pad{'j2'} & $pad{'k2'} & $pad{'l2'});\n") if defined $pad{'m2'};
  &qcode("$pad{'n1'} = !($pad{'k1'} & $pad{'l1'} & $pad{'m1'});\n") if defined $pad{'n1'};
  &qcode("$pad{'s2'} = !($pad{'n2'} & $pad{'p2'} & $pad{'r2'});\n") if defined $pad{'s2'};
  &qcode("$pad{'u1'} = !($pad{'p1'} & $pad{'r1'} & $pad{'s1'});\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = !($pad{'t2'} & $pad{'u2'} & $pad{'v2'});\n") if defined $pad{'v1'};
}
$hidden{'m135'} = 0;

sub m139 {
  &qcode("$pad{'j2'} = !($pad{'a1'} & $pad{'b1'} & $pad{'c1'} & $pad{'d1'} & $pad{'d2'} & $pad{'e2'} & $pad{'f2'} & $pad{'h2'});\n") if defined $pad{'j2'};
  &qcode("$pad{'p2'} = !($pad{'f1'} & $pad{'h1'} & $pad{'j1'} & $pad{'k1'} & $pad{'k2'} & $pad{'l2'} & $pad{'m2'} & $pad{'n2'});\n") if defined $pad{'p2'};
  &qcode("$pad{'v2'} = !($pad{'m1'} & $pad{'n1'} & $pad{'p1'} & $pad{'r1'} & $pad{'r2'} & $pad{'s2'} & $pad{'t2'} & $pad{'u2'});\n") if defined $pad{'v2'};
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m139'} = 0;

sub m141 {
  &ocassign($pad{'a1'}, "$pad{'n2'} & $pad{'p2'} # $pad{'r2'} & $pad{'s2'} # $pad{'r1'} & $pad{'s1'} # $pad{'n1'} & $pad{'p1'}") if defined $pad{'a1'};
  &ocassign($pad{'b1'}, "$pad{'c1'} & $pad{'d1'} # $pad{'h1'} & $pad{'j1'} # $pad{'j2'} & $pad{'k2'} # $pad{'e1'} & $pad{'f1'}") if defined $pad{'b1'};
  &qcode("$pad{'f2'} = !$pad{'d2'};\n") if defined $pad{'f2'};
  &qcode("$pad{'h2'} = !$pad{'e2'};\n") if defined $pad{'h2'};
  &ocassign($pad{'k1'}, "$pad{'l1'} & $pad{'m1'} # $pad{'u1'} & $pad{'v1'} # $pad{'l2'} & $pad{'m2'}") if defined $pad{'k1'};
  &ocassign($pad{'t2'}, "$pad{'u2'} & $pad{'v2'}") if defined $pad{'t2'};
}
$hidden{'m141'} = 0;

sub m155 {
  &chip('sn74154', 1 => $pad{'l1'}, 2 => $pad{'s1'}, 3 => $pad{'r1'},
    4 => $pad{'p1'}, 5 => $pad{'n1'}, 6 => $pad{'m1'}, 7 => $pad{'t2'},
    8 => $pad{'s2'}, 9 => $pad{'r2'}, 10 => $pad{'p2'}, 11 => $pad{'n2'},
    13 => $pad{'j2'}, 14 => $pad{'h2'}, 15 => $pad{'f2'}, 16 => $pad{'e2'},
    17 => $pad{'k2'}, 18 => $pad{'l2'}, 19 => $pad{'m2'}, 20 => $pad{'k1'},
    21 => $pad{'j1'}, 22 => $pad{'h1'}, 23 => $pad{'f1'});
}
$hidden{'m155'} = 0;

sub m159 {
  &chip('sn74181', 1 => $pad{'l1'}, 2 => $pad{'s1'}, 3 => $pad{'r1'},
    4 => $pad{'p1'}, 5 => $pad{'n1'}, 6 => $pad{'m1'}, 7 => $pad{'t2'},
    8 => $pad{'s2'}, 9 => $pad{'r2'}, 10 => $pad{'p2'}, 11 => $pad{'n2'},
    13 => $pad{'j2'}, 14 => $pad{'h2'}, 15 => $pad{'f2'}, 16 => $pad{'e2'},
    17 => $pad{'k2'}, 18 => $pad{'l2'}, 19 => $pad{'m2'}, 20 => $pad{'k1'},
    21 => $pad{'j1'}, 22 => $pad{'h1'}, 23 => $pad{'f1'});
}
$hidden{'m159'} = 0;

sub m169 {
  &qcode("$pad{'a1'} = !($pad{'b1'} & !($pad{'c1'} & $pad{'d1'}" .
         " # $pad{'f2'} & $pad{'h1'}" .
         " # $pad{'e2'} & $pad{'f1'}" .
         " # $pad{'d2'} & $pad{'e1'}));\n") if defined $pad{'a1'};
  &qcode("$pad{'k1'} = !($pad{'j1'} & !($pad{'c1'} & $pad{'h2'}" .
         " # $pad{'f2'} & $pad{'l2'}" .
         " # $pad{'e2'} & $pad{'k2'}" .
         " # $pad{'d2'} & $pad{'j2'}));\n") if defined $pad{'k1'};
  &qcode("$pad{'m1'} = !($pad{'l1'} & !($pad{'m2'} & $pad{'n1'}" .
         " # $pad{'r2'} & $pad{'s1'}" .
         " # $pad{'p2'} & $pad{'r1'}" .
         " # $pad{'n2'} & $pad{'p1'}));\n") if defined $pad{'m1'};
  &qcode("$pad{'v2'} = !($pad{'u2'} & !($pad{'m2'} & $pad{'s2'}" .
         " # $pad{'r2'} & $pad{'v1'}" .
         " # $pad{'p2'} & $pad{'u1'}" .
         " # $pad{'n2'} & $pad{'t2'}));\n") if defined $pad{'v2'};
}
$hidden{'m169'} = 0;

sub m205 {
  &chip('sn7474', 1 => $pad{'d2'}, 2 => $pad{'f2'}, 3 => $pad{'e2'},
    4 => $pad{'h2'}, 5 => $pad{'j2'}, 6 => $pad{'k2'});
  &chip('sn7474', 8 => $pad{'f1'}, 9 => $pad{'e1'}, 10 => $pad{'d1'},
    11 => $pad{'b1'}, 12 => $pad{'c1'}, 13 => $pad{'a1'});
  &chip('sn7474', 1 => $pad{'l2'}, 2 => $pad{'n2'}, 3 => $pad{'m2'},
    4 => $pad{'p2'}, 5 => $pad{'r2'}, 6 => $pad{'s2'});
  &chip('sn7474', 8 => $pad{'n1'}, 9 => $pad{'m1'}, 10 => $pad{'l1'},
    11 => $pad{'j1'}, 12 => $pad{'k1'}, 13 => $pad{'h1'});
  &chip('sn7474', 1 => $pad{'p1'}, 2 => $pad{'s1'}, 3 => $pad{'r1'},
    4 => $pad{'t2'}, 5 => $pad{'u2'}, 6 => $pad{'v2'});
  &qcode("$pad{'u1'} = 'b'1;\n") if defined $pad{'u1'};
  &qcode("$pad{'v1'} = 'b'1;\n") if defined $pad{'v1'};
}
$hidden{'m205'} = 0;

sub m212 {
  # These are used inside, even if their pads are NC.
  &need('d1', 'f1', 'h1', 'h2', 'k1', 'k2');
  &chip('sn7474',
    2 => "!($pad{'l1'} & $pad{'m1'} # $pad{'l2'} & $pad{'n1'} # $pad{'p2'} & $pad{'u2'} # $pad{'f1'} & $pad{'p1'})",
    3 => $pad{'c1'}, 4 => $pad{'b1'}, 5 => $pad{'d2'}, 6 => $pad{'d1'});
  &chip('sn7474', 8 => $pad{'f1'}, 9 => $pad{'e1'}, 10 => $pad{'b1'},
    11 => $pad{'c1'},
    12 => "!($pad{'d1'} & $pad{'l1'} # $pad{'m2'} & $pad{'n1'} # $pad{'r1'} & $pad{'u2'} # $pad{'h2'} & $pad{'p1'})");
  &chip('sn7474',
    2 => "!($pad{'f1'} & $pad{'l1'} # $pad{'n1'} & $pad{'n2'} # $pad{'s1'} & $pad{'u2'} # $pad{'h1'} & $pad{'p1'})",
    3 => $pad{'c1'}, 4 => $pad{'b1'}, 5 => $pad{'e2'}, 6 => $pad{'h2'});
  &chip('sn7474', 8 => $pad{'h1'}, 9 => $pad{'f2'}, 10 => $pad{'b1'},
    11 => $pad{'c1'},
    12 => "!($pad{'h2'} & $pad{'l1'} # $pad{'n1'} & $pad{'r2'} # $pad{'u1'} & $pad{'u2'} # $pad{'k2'} & $pad{'p1'})");
  &chip('sn7474',
    2 => "!($pad{'h1'} & $pad{'l1'} # $pad{'n1'} & $pad{'v1'} # $pad{'a1'} & $pad{'u2'} # $pad{'k1'} & $pad{'p1'})",
    3 => $pad{'c1'}, 4 => $pad{'b1'}, 5 => $pad{'j2'}, 6 => $pad{'k2'});
  &chip('sn7474', 8 => $pad{'k1'}, 9 => $pad{'j1'}, 10 => $pad{'b1'},
    11 => $pad{'c1'},
    12 => "!($pad{'k2'} & $pad{'l1'} # $pad{'n1'} & $pad{'v2'} # $pad{'t2'} & $pad{'u2'} # $pad{'p1'} & $pad{'s2'})");
}
$hidden{'m212'} = 0;

sub m217 {
  # These are used inside, even if their pads are NC.
  &need('b1', 'c1', 'e2', 'f2', 'j2', 'k1', 'm2', 'p2', 'r1', 'r2', 't2',
    'u2');
  &ocassign($pad{'j1'}, "$pad{'k1'} & $pad{'m1'}") if defined $pad{'j1'};
  &ocassign($pad{'k2'}, "$pad{'j2'} & $pad{'m1'}") if defined $pad{'k2'};
  &ocassign($pad{'l1'}, "$pad{'m1'} & $pad{'m2'}") if defined $pad{'l1'};
  &ocassign($pad{'n1'}, "$pad{'m1'} & $pad{'r1'}") if defined $pad{'n1'};
  &chip('sn7474', 1 => $pad{'v2'}, 2 => $pad{'e2'}, 3 => $pad{'r2'},
    4 => "!($pad{'k1'} & $pad{'l2'})", 5 => $pad{'f2'}, 6 => $pad{'e2'});
  &chip('sn7474', 8 => $pad{'c1'}, 9 => $pad{'b1'},
    10 => "!($pad{'j2'} & $pad{'l2'})", 11 => $pad{'e2'}, 12 => $pad{'c1'},
    13 => $pad{'v2'});
  &chip('sn7474', 1 => $pad{'s2'}, 2 => $pad{'f2'}, 3 => $pad{'n2'},
    4 => "!($pad{'d1'} & $pad{'e1'})", 5 => $pad{'k1'}, 6 => $pad{'a1'});
  &chip('sn7474', 8 => $pad{'h2'}, 9 => $pad{'j2'},
    10 => "!($pad{'d2'} & $pad{'e1'})", 11 => $pad{'n2'}, 12 => $pad{'b1'},
    13 => $pad{'s2'});
  &chip('sn7474', 1 => $pad{'s2'}, 2 => $pad{'t2'}, 3 => $pad{'n2'},
    4 => "!($pad{'e1'} & $pad{'h1'})", 5 => $pad{'r1'}, 6 => $pad{'s1'});
  &chip('sn7474', 8 => $pad{'p1'}, 9 => $pad{'m2'},
    10 => "!($pad{'e1'} & $pad{'f1'})", 11 => $pad{'n2'}, 12 => $pad{'p2'},
    13 => $pad{'s2'});
  &chip('sn7474', 1 => $pad{'v2'}, 2 => $pad{'u2'}, 3 => $pad{'v1'},
    4 => "!($pad{'l2'} & $pad{'r1'})", 5 => $pad{'t2'}, 6 => $pad{'u2'});
  &chip('sn7474', 8 => $pad{'r2'}, 9 => $pad{'p2'},
    10 => "!($pad{'l2'} & $pad{'m2'})", 11 => $pad{'u2'}, 12 => $pad{'r2'},
    13 => $pad{'v2'});
}
$hidden{'m217'} = 0;

sub m221 {
  # These are used inside, even if their pads are NC.
  &need('ad1', 'ah2', 'ak2', 'ap2', 'as1', 'av2', 'bb1', 'be2', 'bh2', 'bk2',
    'bn2', 'bt2', 'bv1', 'bv2');
  local($n1, $n2, $n3, $n4) = &internal(4);
  &qcode("$pad{'aa1'} = !($pad{'an2'} & $pad{'bv1'}" .
         " # $pad{'am2'} & $pad{'bk2'}" .
         " # $pad{'bn2'} & !$pad{'am2'}" .
         " # $pad{'as1'} & !$pad{'an2'});\n") if defined $pad{'aa1'};
  &qcode("$pad{'ab2'} = $n1;\n") if defined $pad{'ab2'};
  &qcode("$pad{'ad1'} = !($pad{'ab1'} & $pad{'ae1'}" .
         " # $pad{'af1'} & $pad{'ak2'}" .
         " # $pad{'ah2'} & $pad{'aj2'}" .
         " # $pad{'ac1'} & !$pad{'an2'});\n") if defined $pad{'ad1'};
  &qcode("$pad{'ap2'} = !($pad{'bd1'} & $n1 & !$n3" .
         " # $pad{'be1'} & !$n1 & $n3" .
         " # $pad{'ar2'} & $pad{'as2'}" .
         " # $pad{'au1'}" .
         " # $pad{'at2'} & $n1" .
         " # $pad{'bh1'} & !$n1);\n") if defined $pad{'ap2'};
  &qcode("$pad{'av2'} = !($pad{'ae1'} & $pad{'ah2'}" .
         " # $pad{'af1'} & $pad{'al2'}" .
         " # $pad{'ac1'} & !$pad{'am2'}" .
         " # $pad{'aj2'} & $pad{'ak2'});\n") if defined $pad{'av2'};
  &qcode("$pad{'bd2'} = !$n2;\n") if defined $pad{'bd2'};
  &qcode("$pad{'bf1'} = $n3;\n") if defined $pad{'bf1'};
  &qcode("$pad{'bh2'} = !($pad{'bd1'} & $n2 & !$n4" .
         " # $pad{'be1'} & !$n2 & $n4" .
         " # $pad{'as2'} & $pad{'bj1'}" .
         " # $pad{'bk1'}" .
         " # $pad{'at2'} & $n2" .
         " # $pad{'bh1'} & !$n2);\n") if defined $pad{'bh2'};
  &qcode("$pad{'bj2'} = $n2;\n") if defined $pad{'bj2'};
  &qcode("$pad{'br1'} = !$n4;\n") if defined $pad{'br1'};
  &qcode("$pad{'br2'} = $n4;\n") if defined $pad{'br2'};
  &qcode("$pad{'bs1'} = !$n3;\n") if defined $pad{'bs1'};
  &qcode("$pad{'bs2'} = !(!$n2 & $n4" .
         " # $n1 & !$n3" .
         " # !$n1 & $n3" .
         " # $n2 & !$n4);\n") if defined $pad{'bs2'};
  &qcode("$pad{'bt2'} = !($pad{'aj1'} & $n1" .
         " # $pad{'af2'}" .
         " # $pad{'ad2'} & $pad{'ae2'}" .
         " # $pad{'ak1'} & !$pad{'bb1'}" .
         " # $pad{'an1'} & $pad{'bl2'}" .
         " # $pad{'ap1'} & $n3" .
         " # $pad{'ar1'} & $pad{'as1'}" .
         " # $pad{'al1'} & $pad{'av1'});\n") if defined $pad{'bt2'};
  &qcode("$pad{'bu1'} = !$n1;\n") if defined $pad{'bu1'};
  &qcode("$pad{'bu2'} = !($pad{'bv2'} & !$n2" .
         " # $n1 & !$pad{'bt2'}" .
         " # $pad{'bt2'} & !$n1" .
         " # $n2 & !$pad{'bv2'});\n") if defined $pad{'bu2'};
  &qcode("$pad{'bv2'} = !($pad{'bl2'} & $pad{'bp1'}" .
         " # $pad{'bp2'} & $n4" .
         " # $pad{'bm2'} & $pad{'bn2'}" .
         " # $pad{'av1'} & $pad{'bl1'}" .
         " # $pad{'aj1'} & $n2" .
         " # $pad{'bn1'}" .
         " # $pad{'ad2'} & $pad{'bm1'}" .
         " # $pad{'ak1'} & !$pad{'be2'});\n") if defined $pad{'bv2'};
  &chip('sn7482', 1 => $pad{'ak2'}, 2 => $pad{'bh2'}, 3 => $pad{'bv2'},
    5 => $pad{'am1'}, 10 => $pad{'ah1'}, 12 => $pad{'ah2'}, 13 => $pad{'bt2'},
    14 => $pad{'ap2'});
  &chip('sn7474', 2 => $pad{'av2'}, 3 => $pad{'au2'}, 5 => $n2);
  &chip('sn7474', 9 => $n1, 11 => $pad{'au2'}, 12 => $pad{'ad1'});
  &chip('sn7474', 2 => $pad{'av2'}, 3 => $pad{'bc1'}, 5 => $n4);
  &chip('sn7474', 9 => $n3, 11 => $pad{'bc1'}, 12 => $pad{'ad1'});
  &chip('sn7474', 2 => $pad{'av2'}, 3 => $pad{'ba1'}, 6 => $pad{'be2'});
  &chip('sn7474', 8 => $pad{'bb1'}, 11 => $pad{'ba1'}, 12 => $pad{'ad1'});
  &chip('sn7474', 2 => $pad{'av2'}, 3 => $pad{'bf2'}, 5 => $pad{'bn2'},
    6 => $pad{'bk2'});
  &chip('sn7474', 8 => $pad{'bv1'}, 9 => $pad{'as1'}, 11 => $pad{'bf2'},
    12 => $pad{'ad1'});
}
$hidden{'m221'} = 0;

sub m222 {
  # These are used inside, even if their pads are NC.
  &need('ad1', 'ah1', 'ah2', 'an1', 'an2', 'ar1', 'at2', 'bb1', 'bb2', 'bd1',
    'bd2', 'bn1', 'bp1', 'br2', 'bv2');
  local($n1, $n2, $n3) = &internal(3);
  &qcode("$pad{'an2'} = !($pad{'ad2'} & $n3" .
         " # $pad{'ap2'}" .
         " # $pad{'ar2'} & $pad{'as1'}" .
         " # $pad{'ae2'} & $pad{'am2'}" .
         " # $pad{'al2'} & $pad{'an1'}" .
         " # $pad{'ap1'} & $pad{'ar1'}" .
         " # $pad{'as2'} & $pad{'at2'}" .
         " # $pad{'al1'} & $pad{'am1'});\n") if defined $pad{'an2'};
  &qcode("$pad{'bb1'} = !($pad{'bd1'} & $pad{'bk1'}" .
         " # $pad{'be1'} & $pad{'bl1'}" .
         " # $pad{'bf1'} & $pad{'bh1'}" .
         " # $pad{'bc1'} & $pad{'bs1'}" .
         " # $pad{'bh2'} & $pad{'bu1'}" .
         " # $pad{'bj1'} & $pad{'bl2'});\n") if defined $pad{'bb1'};
  &qcode("$pad{'bb2'} = !($pad{'ad2'} & $pad{'bd2'}" .
         " # $pad{'af1'}" .
         " # $pad{'ae1'} & $pad{'ae2'}" .
         " # $pad{'ab2'} & $pad{'ac1'}" .
         " # $pad{'ah1'} & $pad{'ap1'}" .
         " # $pad{'ah2'} & $pad{'al2'}" .
         " # $pad{'af2'} & $pad{'al1'}" .
         " # $pad{'ad1'} & $pad{'as2'});\n") if defined $pad{'bb2'};
  &qcode("$pad{'bn1'} = !($pad{'bk1'} & $pad{'bp1'}" .
         " # $pad{'bf1'} & $pad{'br1'}" .
         " # $pad{'bj2'} & $pad{'bs1'}" .
         " # $pad{'bl1'} & $pad{'bm1'}" .
         " # $pad{'bp2'} & $pad{'bu1'}" .
         " # $pad{'bm2'} & $pad{'bn2'}" .
         " # $pad{'bk2'} & $pad{'bl2'});\n") if defined $pad{'bn1'};
  &qcode("$pad{'br2'} = !$n1;\n") if defined $pad{'br2'};
  &qcode("$pad{'bv1'} = !(!$pad{'bs2'} & $n3 # $pad{'bs2'} & !$n3);\n") if defined $pad{'bv1'};
  &qcode("$pad{'bv2'} = !$n2;\n") if defined $pad{'bv2'};
  &chip('sn7474', 2 => $pad{'br2'}, 3 => $pad{'ak1'}, 5 => $pad{'ah1'});
  &chip('sn7474', 9 => $pad{'ad1'}, 11 => $pad{'au2'}, 12 => $pad{'br2'});
  &chip('sn7474', 2 => $pad{'bv2'}, 3 => $pad{'aa1'}, 5 => $pad{'an1'},
    6 => $pad{'aj2'});
  &chip('sn7474', 8 => $pad{'ab1'}, 9 => $pad{'ah2'}, 11 => $pad{'aa1'},
    12 => $pad{'br2'});
  &chip('sn7474', 2 => $pad{'bv2'}, 3 => $pad{'au2'}, 5 => $pad{'at2'});
  &chip('sn7474', 9 => $pad{'ar1'}, 11 => $pad{'ak1'}, 12 => $pad{'bv2'});
  &chip('sn7474', 2 => $pad{'bv2'}, 3 => $pad{'aj1'}, 5 => $pad{'au1'});
  &chip('sn7474', 9 => $pad{'ak2'}, 11 => $pad{'aj1'}, 12 => $pad{'br2'});
  &chip('sn7482', 1 => $n1, 2 => $pad{'bb2'}, 3 => $pad{'bb1'},
    5 => $pad{'ba1'}, 10 => $pad{'av2'}, 12 => $n2, 13 => $pad{'an2'},
    14 => $pad{'bn1'});
  &chip('sn7474', 1 => "!($pad{'bf2'} & !$pad{'bp1'})", 2 => $pad{'bd2'},
    3 => $pad{'be2'}, 4 => "!($pad{'bf2'} & $pad{'bp1'})", 5 => $n3);
  &chip('sn7474', 9 => $pad{'bd2'}, 10 => "!($pad{'bd1'} & $pad{'bf2'})",
    11 => $pad{'be2'}, 12 => $pad{'av1'},
    13 => "!($pad{'bf2'} & !$pad{'bd1'})");
  &chip('sn7474', 2 => $pad{'bv2'}, 3 => $pad{'bt2'}, 5 => $pad{'bp1'});
  &chip('sn7474', 9 => $pad{'bd1'}, 11 => $pad{'bt2'}, 12 => $pad{'br2'});
  &qcode("$pad{'bu2'} = 'b'1;\n") if defined $pad{'bu2'};
}
$hidden{'m222'} = 0;

sub m238 {
  &chip('sn74193', 1 => $pad{'k1'}, 2 => $pad{'l1'}, 3 => $pad{'l2'},
    4 => $pad{'k2'}, 5 => $pad{'j2'}, 6 => $pad{'h2'}, 7 => $pad{'f2'},
    9 => $pad{'d2'}, 10 => $pad{'e2'}, 11 => $pad{'d1'}, 12 => $pad{'e1'},
    13 => $pad{'f1'}, 14 => $pad{'h1'}, 15 => $pad{'j1'});
  &chip('sn74193', 1 => $pad{'u1'}, 2 => $pad{'v1'}, 3 => $pad{'v2'},
    4 => $pad{'u2'}, 5 => $pad{'s2'}, 6 => $pad{'r2'}, 7 => $pad{'p2'},
    9 => $pad{'m2'}, 10 => $pad{'n2'}, 11 => $pad{'m1'}, 12 => $pad{'n1'},
    13 => $pad{'p1'}, 14 => $pad{'r1'}, 15 => $pad{'s1'});
}
$hidden{'m238'} = 0;

sub m611 {
  &qcode("$pad{'b1'} = !$pad{'a1'};\n") if defined $pad{'b1'};
  &qcode("$pad{'e1'} = !$pad{'d1'};\n") if defined $pad{'e1'};
  &qcode("$pad{'f2'} = !$pad{'e2'};\n") if defined $pad{'f2'};
  &qcode("$pad{'h1'} = !$pad{'f1'};\n") if defined $pad{'h1'};
  &qcode("$pad{'j2'} = !$pad{'h2'};\n") if defined $pad{'j2'};
  &qcode("$pad{'k1'} = !$pad{'j1'};\n") if defined $pad{'k1'};
  &qcode("$pad{'l2'} = !$pad{'k2'};\n") if defined $pad{'l2'};
  &qcode("$pad{'m1'} = !$pad{'l1'};\n") if defined $pad{'m1'};
  &qcode("$pad{'p1'} = !$pad{'n1'};\n") if defined $pad{'p1'};
  &qcode("$pad{'r2'} = !$pad{'p2'};\n") if defined $pad{'r2'};
  &qcode("$pad{'s1'} = !$pad{'r1'};\n") if defined $pad{'s1'};
  &qcode("$pad{'t2'} = !$pad{'s2'};\n") if defined $pad{'t2'};
  &qcode("$pad{'u1'} = !$pad{'v1'};\n") if defined $pad{'u1'};
  &qcode("$pad{'v2'} = !$pad{'u2'};\n") if defined $pad{'v2'};
  &qcode("$pad{'d2'} = 'b'1;\n") if defined $pad{'d2'};
}
$hidden{'m611'} = 0;


sub empty {
}
$hidden{'empty'} = 0;


# Capacitors generate warnings unless connected across supplies.
sub c_us {
  warn "warning: non-bypass capacitor deleted: $part\n"
    unless $pad{'1'} =~ /'/ && $pad{'2'} =~ /'/;
}
$hidden{'c_us'} = 0;

sub cpol_use {
  warn "warning: non-bypass capacitor deleted: $part\n"
    unless $pad{'+'} =~ /'/ && $pad{'-'} =~ /'/;
}
$hidden{'cpol_use'} = 0;

# Resistors generate a warning unless one of their pins is 
# a supply pin.
# BUGBUG: This is never called -- resistors are now modeled
# as connectors!
sub r_us_ {
  local($tmp) = $pad{1};
  $tmp = $pad{2} unless $tmp =~ /'/;
die "got here\n";
  if ($tmp !~ /'/) {
    # It is too late to declare the signals as %con here.
    # (The interface for the module has already been output.)
    warn "warning: non-pullup resistor converted to connector: $part\n";
    return;
  }
  $tmp = $pad{1};
  $tmp = $pad{2} if $tmp =~ /'/;
  &qcode("$tmp = 'b'1;\n") if !$out{$tmp} && !defined $con{$tmp};
}
$hidden{'r_us_'} = 0;

#
# Assignments for OC pins are required to be of the form:
# !$lh = $rh;
# Since it is illegal in CUPL to assign a symbol more than 
# once, we pool these here, and ultimately generate:
# $lh = 'b'0;
# $lh.oe = ($rh1) # ... # ($rhn);
# to get open collector behavior.
#
%ocassign = ();
sub ocassign {
  local($lh, $rh) = @_;

  local($_) = $rh; s/\r*\n//g;
  local($indent) = $lh; $indent =~ s/./ /g;
#warn "info: edebug is $edebug\n";
  $rh = &expression($indent);
  return if $lh !~ /\w/; # Not connected.
  if (!$oc{$lh}) {
    # The template knows better than the pin direction in the library.
    warn "warning: $part ($partlist{$part}) is open collector, " .
         "but the library has no OC pin on $lh\n";
    $oc{$lh} = 1;
  }
  &qcode("/* $lh = !($rh);");
  $qcode =~ s/\r*\n$//;
  &qcode(" */\n");
  if (defined $ocassign{$lh}) {
    $ocassign{$lh} .= "\n$indent # ($rh)";
  } else {
    $ocassign{$lh} = "($rh)";
  }
}

#
# Assignments for tri-state outputs.  Like the open collector ones, they are
# pooled, because several of them may be on the same signal.  If they are,
# the result is whatever the enabled output is:
#   $lh = ($oe1) & ($rh1) # ... # ($oen) & ($rhn);
#   $lh.oe = ($oe1) # ... # ($oen);
# Open collector outputs on the same signal are ones that drive it low.
#
%triassign = ();
sub triassign {
  local($lh, $rh, $oe) = @_;
  push(@{$triassign{$lh}}, [$rh, $oe]);
}

#
# The argument is the basename for the project.
#
$stem = $ARGV[0] || die "usage: $0 <project>";

#
# Read the Part List.  Remember the part's device/value, 
# and whether it is a connector.
# Also assemble a list of devices used.
#
 
%partlist = %connector = ();
%used = ();

open(INPUT, "${stem}prts.txt") || die "${stem}prts.txt (partlist): $!";
while (<INPUT>) {
  last if /^Part\s/;
}
while (<INPUT>) {
  y/A-Z/a-z/;
  if (/^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)/) {
    ($part, $value, $device, $pack, $lib, $foo) = ($1, $2, $3, $4, $5, $6);
    ($device, $pack, $lib) = ($pack, $lib, $foo) if $device =~ /[%]/;
  } else {
    next unless /^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)/;
    ($part, $value, $device, $pack, $lib) = ($1, $2, $3, $4, $5);
  }
  if (($lib eq "rcl") || $device eq "c-us") {
    # Value is set, but not needed.  Also, numeric part of the
    # device name encodes the package size, which is not needed.
    $device =~ s/\d.*//;
    $value = $device;
  }
#print STDERR "'$part' '$value' '$device' '$pack' '$lib'\n" if $part eq 'r35';
  $part =~ s/-/_/g;
  $value =~ s/-/_/g;
  $device =~ s/-/_/g;
# next if $value =~ /^sw_dip/;
  $device = $value if $value =~ /^ma\d+_\d/;
  next unless $part =~ /\w+/;
  next unless $value =~ /\w+/;
  next unless $device =~ /\w+/;
  $device =~ s/x$//;
  $device =~ s/-array$//;
  $value = 'cpol_use' if $device =~ /^cpol/;
  $value = $device if $device eq 'r';
  $value = $device if $device =~ /^r-us/;
  warn "info: $value ne $device\n" unless $value eq $device;
  next if $value eq "spare";
  $value =~ s:/.*::;
  $value =~ s/^3341$/f3341/; # FIFO memory
  $value =~ s/^1138/sp38/;
  $value =~ s/^38/sp38/;
  $value =~ s/^8t/ds88/;
  $value =~ s/^88/ds88/;
  $value =~ s/^974/74/;
  $value =~ s/^74s/74/;
  $value =~ s/^74ls/74/;
  $value =~ s/^74act/74/;
  $value =~ s/^74hct/74/;
  $value =~ s/^74als/74/;
  $value =~ s/^lm(.*)n/lm\1/;
  $value =~ s/^(74.*)$/sn\1/;
  $value =~ s/^sn74(.*)nt$/sn74\1/;
  $value =~ s/^sn74(.*)n/sn74\1/;
  $value =~ s/^(88.*)$/ds\1/;
  $value =~ s/^(82.*)$/dec\1/;
  # Find a close relative, if we don't have code for this exact part.
  if (!defined $hidden{$value}) {
    local($other) = $value;
    $other =~ s/^sn74(h|l|s|f|c|hc|ac)(\d+)$/sn74$2/; # Another family
    $other =~ s/^([a-z]\d{3})x$/$1/; # Same module, drawn as gates
    $value = $other if defined $hidden{$other};
  }
  $partlist{$part} = $value;
  #
  # This is probably made redundant by the assumption that, if we
  # don't have code for it, it should be made a connector.
  #
  $connector{$part} = ($pack =~ /^con-/);
  $connector{$part} = 1 if $pack =~ /^wirepad$/;
  $connector{$part} = 1 if $pack =~ /^do35-/;
  $connector{$part} = 1 if $pack =~ /^to5$/;
  $connector{$part} = 1 if $device =~ /^edg/;
  $connector{$part} = 1 if $pack =~ /^edg/;
  $connector{$part} = 1 if $device =~ /^r_us/;
  $connector{$part} = 1 if $device =~ /^j5mm/;
  $connector{$part} = 1 if $device =~ /^j10mm/;
  $connector{$part} = 1 if $device =~ /^jumper4/;
  $connector{$part} = 1 if $device =~ /^dec40pin/;
  $connector{$part} = 1 if $device =~ /^b3f/;
  $connector{$part} = 1 if $device =~ /^0r2/;
  $connector{$part} = 1 if $device =~ /^275p$/;
  $connector{$part} = 1 if $device =~ /^g09r/;
  $connector{$part} = 1 if $device =~ /^w\d\d\d$/;
  # If we will be unable to translate it later, mark it a connector now.
  warn "warning: making $part/$value/$hidden{$value} a connector\n"
    unless defined $hidden{$value};
  $connector{$part} = 1 unless defined $hidden{$value};
  $used{$value} = 1;
}

#
# Sometimes, we need to generate a signal name that 
# wasn't in the Eagle model.  Do that here.
$gnext = 0;
sub gnext {
  return "gdollar_" . $gnext++;
}

#
# Map a signal name from Eagle to something legal 
# in  CUPL.
#
$renamed = 0;
%eagle2pld = %pld2eagle = ();
# These mean something to CUPL or to Verilog.
%reserved = map {$_ => 1} qw(and or not xor nand nor xnor buf end begin case
  if else for while repeat wait input output inout reg wire real time integer
  event task function module table parameter assign always initial force
  release disable supply0 supply1 tri strong0 strong1 pull0 pull1 weak0 weak1
  small medium large default edge fork join pin node name date device field
  min property sequence condition append);
sub eagle2pld {
  local($eagle) = @_;
  return $eagle2pld{$eagle} if defined $eagle2pld{$eagle};

  local($signal) = $eagle;
  $signal =~ s/!!//g; # Double negation
  # Fix up signal name.
  $signal = "'b'1" if $signal eq "vcc";
  $signal = "'b'0" if $signal eq "gnd";
  $signal =~ s/^[\+]//;
  $signal =~ s/_$/_l/;
  $signal =~ s/_low$/_l/;
  $signal =~ s/[.]/_/;
  $signal =~ s/[\(]/_lp_/g;
  $signal =~ s/[\)]/_rp_/g;
  $signal =~ s/[\[]/_lb_/g;
  $signal =~ s/[\]]/_rb_/g;
  $signal =~ s/[\\]/_l/g;
  $signal =~ s/^!(.*)/\1_l/g;
  $signal =~ s/[\+]/_or_/g;
  $signal =~ s/[\*]/_and_/g unless $signal =~ /^[*]/;
  $signal =~ s/[\-@\/]/_/g;
  $signal =~ s/[\$]/_t_/;
  $signal =~ s/^(n_t_\d+)$/\1x/;
  $signal =~ s/\\$/_l/;
  $signal =~ s/__+/_/g;
  $signal =~ s/^_//;
  $signal =~ s/_$//;
  $signal =~ s/_[!]/_not_/;
  $signal =~ s/(\w)[!]/\1_not_/;
  # Anything else that isn't legal in a name.
  if ($signal !~ /^([*]|'b'[01]$)/) {
    $signal =~ s/=/_eq_/g;
    $signal =~ s/</_lt_/g;
    $signal =~ s/>/_gt_/g;
    $signal =~ s/&/_and_/g;
    $signal =~ s/\W/_/g;
    $signal =~ s/__+/_/g;
  }
  $signal .= '_h' if $reserved{$signal};
  $signal =~ s/^/n/ if $signal =~ /^\d/;
  # CUPL symbol names are limited to about 60 characters.
  if (length($signal) > 60) {
    &qcode("/* Converted name $signal is too long. */\n");
    $signal = "renamed" . $renamed++;
    &qcode("/* ... using name $signal instead. */\n");
  }
  # Two nets with different names in Eagle aren't connected, so they can't
  # have the same name here.
  if ($signal !~ /^([*]|'b'[01]$|nc$)/) {
    local($base, $n) = ($signal, 2);
    while (defined $pld2eagle{$signal}) {
      $signal = "${base}_net" . $n++;
    }
    warn "warning: $eagle isn't $pld2eagle{$base}, so naming it $signal\n"
      if $signal ne $base;
  }
  $pld2eagle{$signal} = $eagle;
  $eagle2pld{$eagle} = $signal;
  return $signal;
}

#
# Scan the pin file, keeping track of which pin directions
# are used for which signals.
#
%in = %out = %con = ();
open(INPUT, "${stem}pins.txt") || die "${stem}pins.txt (pinlist): $!";
while (<INPUT>) {
  last if /^Part/;
}
undef $part;
while (<INPUT>) {
  chomp;
  s/\r$//;
  y/A-Z/a-z/;
  if (/^$/) {
    undef $part;
    next;
  }
  if (/^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)/) {
    # Some parts are in the board, but not the schematic.
    # (Ignore them).
    ($p, $pad, $pin, $dir, $signal) = ($1, $2, $3, $4, $5);
    $p =~ s/-/_/g;
    next unless defined $partlist{$p};
    $part = $p;
    undef %pin;
  } else {
    die "$_" unless /^\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)/;
    ($pad, $pin, $dir, $signal) = ($1, $2, $3, $4);
    next unless $part;
  }
  $signal = &eagle2pld($signal); # Fix up signal name.
  if ($connector{$part}) {
    # Just make a note of signals that go to a connector pin.
    $con{$signal} = 1;
#   next;
  }
  # Fix numeric pad names.
  $pad =~ s/^/p/ if $pad =~ /^\d/;
  # Fix numeric pin names.
  $pin =~ s/^/y/ if $pin =~ /^\d/;
  # Kludge to use pin name (but make it unique).
  $pin{$pin} = 0 unless defined $pin{$pin};
  # Kludge for distant 'g' and 'a' pins on sn74240.
  $pin{$pin} = !$pin{$pin} if $partlist{$part} =~ /sn7424./ && $pin eq 'g';
  $pin{$pin} = !$pin{$pin} if $partlist{$part} =~ /sn7424./ && $pin =~ /^a/;
#VRS
# $pad = "${pin}_$pin{$pin}";
# $pad = $pin unless $pin{$pin};
  $pin{$pin}++;
  $pad =~ s/[\\]/_not/;
  # Ignore passive and power pins
  # Direction may be NC | IN | OUT | I/O | OC | HIZ | SUP | PAS | PWR | SUP
  next if $dir eq 'pas';
  next if $dir eq 'pwr';
  # Ignore unconnected pins.
  next if $signal =~ /^[\*]/;
  next if $signal =~ /^nc$/;
  # Make note of which signals are read and written.
  $in{$signal} = 1 if $dir eq 'in';
  $out{$signal} = 1 if $dir eq 'out';
  $out{$signal} = 1 if $dir eq 'i/o';
  $out{$signal} = 1 if $dir eq 'io';
  $oc{$signal} = 1 if $dir eq 'oc';
  $out{$signal} = 1 if $dir eq 'oc';
  $out{$signal} = 1 if $dir eq 'hiz';
  $signals{$signal} = 1;
}

#
# A net like "+3V" or "+3V_H27V1_H" is a constant, unless something drives it.
#
foreach $eagle (keys %eagle2pld) {
  next unless $eagle =~ /^[+]?3([.]\d+)?v/;
  $signal = $eagle2pld{$eagle};
  next if $out{$signal} || $oc{$signal};
  $eagle2pld{$eagle} = "'b'1";
  delete $signals{$signal};
  delete $con{$signal};
}

#
# Create the output file and output the pin descriptions.
#
open(STDOUT, ">$stem.PLD") || die "$stem.PLD: $!";

($_, $_, $_, $mday, $month, $year, $_) = localtime(time);
$month++;
$year += 1900;
#
# Including the date in the file matches the intent of the
# CUPL designers, but significantly clutters the revision
# log, making files look different that are not.  Stub this
# out, in favor of using the file-system dates and "make".
($month, $mday, $year) = ("XX", "XX", "XXXX");

print "/* This file is generated by topld.pl!! */\r\n";
print "/* Please don't edit it. */\r\n\r\n";
print <<HERE;
Name     $stem ;\r
PartNo   cpld ;\r
Date     $month/$mday/$year ;\r
Revision 01 ;\r
Designer  ;\r
Company   ;\r
Assembly None ;\r
Location E1 ;\r
Device   f1508isptqfp100;\r
HERE
print "\r\n\$DEFINE OPTIMIZE\r\n";
print "\r\n\$UNDEF  OPTIMIZE\r\n";
print "\r\n";
print "/* Input Pins */\r\n";
foreach (sort keys %signals) {
  next if $_ eq "'b'1";
  next if $_ eq "'b'0";
  if (defined($con{$_})) {
    print "pin = $_;\r\n" if defined $in{$_} && !defined $out{$_};
  }
}
print "\r\n";
print "/* Output Pins */\r\n";
foreach (sort keys %signals) {
  next if $_ eq "'b'1";
  next if $_ eq "'b'0";
  if (defined($con{$_})) {
    print "pin = $_;\r\n" if defined $out{$_};
  }
}

#
# Emit the code for $part, now that %pad is complete.
#
sub instantiate {
  return if !$part || $connector{$part};
  &qcode("\n/* $part: $partlist{$part} */\n");
  if (defined $hidden{$partlist{$part}}) {
    eval "&"."$partlist{$part}";
    warn "info: $part ($partlist{$part}) has open inputs, taken as high:$nc{$part}\n"
      if defined $nc{$part};
    # Anything that went wrong means there is logic missing!
    if ($@) {
      warn "error: $part ($partlist{$part}): $@";
      $status = 1;
    }
  } else {
    # Unknown parts will have to be emulated externally, so make them
    # connectors above.
    warn "error: No definition for $part: $partlist{$part}\n";
    $status = 1;
  }
}

#
# Scan the pin file again, instantiating various devices.
#
$status = 0;
&qcode("\n/* Equations */\r\n");
open(INPUT, "${stem}pins.txt") || die "${stem}pins.txt (pinlist): $!";
while (<INPUT>) {
  last if /^Part/;
}
undef $part;
while (<INPUT>) {
  chomp;
  s/\r$//;
  y/A-Z/a-z/;
  if (/^$/) {
    &instantiate;
    undef %pad; # Start fresh accumulating pad bindings.
    undef $part; # Don't keep warning over and over.
    next;
  }
  if (/^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)/) {
    # Some parts are in the board, but not the schematic.
    # (Ignore them).
    ($p, $pad, $pin, $dir, $signal) = ($1, $2, $3, $4, $5);
    $p =~ s/-/_/g;
    next unless defined $partlist{$p};
    $part = $p;
    # No formulae for connectors.
    next if $connector{$part};
    undef %pad;
  } else {
    die "$_" unless /^\s+(\S+)\s+(\S+)\s+(\S+)\s+(\S+)/;
    ($pad, $pin, $dir, $signal) = ($1, $2, $3, $4);
    next unless $part;
  }
  $signal = &eagle2pld($signal); # Fix up signal name.
  next if $connector{$part};
  # Ignore passive and power pins
  # Direction may be NC | IN | OUT | I/O | OC | HIZ | SUP | PAS | PWR | SUP
  # next if $dir eq 'pas';
  next if $dir eq 'pwr';
  # Ignore unconnected pins, which means that inputs read as high.
  $nc{$part} .= " $pad" if $dir eq 'in' && $signal =~ /^[\*]/ && !/unused/;
  next if $signal =~ /^[\*]/;
  $signal = "'b'1" if $signal eq 'nc'; # vrs
  next if $signal =~ /^nc$/;
  $pad{$pad} = $signal;
}
&instantiate; # There might not be a blank line after the last part.

# More inputs, that aren't on a connector.
foreach (sort keys %pulledup) {
  print "pin = $_;\r\n" unless defined $con{$_};
  $con{$_} = 1;
}

print "\r\n";
print "/* Internal nodes */\r\n";
print "\$IFNDEF OPTIMIZE\r\n";
foreach (sort keys %signals) {
  next if defined $con{$_};
  next if $pinnode{$_};
  print "node $_;\r\n";
}
print "\$ENDIF\r\n";
print "\r\n/* Code nodes */\r\n";

&qcode("\n/* Open collector 'wire-or's */\n");
foreach $lh (sort keys %ocassign) {
  next if defined $triassign{$lh};
  # WinCUPL needs this.
  &qcode("property atmel {open_collector=$lh};\n") if $con{$lh};
  # Use qcode to get peep-hole optimization.
  &qcode("!$lh = $ocassign{$lh};\n");
  &qcode("$lh.oe = $ocassign{$lh};\n") if $con{$lh};
}

if (%triassign) {
  &qcode("\n/* Tri-state outputs */\n");
  foreach $lh (sort keys %triassign) {
    @t = @{$triassign{$lh}};
    if (@t == 1 && !defined $ocassign{$lh}) {
      ($rh, $oe) = @{$t[0]};
    } else {
      $rh = join(" # ", map {"($$_[1])&($$_[0])"} @t);
      $oe = join(" # ", map {"($$_[1])"} @t);
      $oe .= " # $ocassign{$lh}" if defined $ocassign{$lh};
      $oe =~ s/\n\s*/ /g;
    }
    &qcode("$lh = $rh;\n");
    &qcode("$lh.oe = $oe;\n");
  }
}

# CUPL allows only one assignment to a signal.  Several outputs that do
# exactly the same thing are fine (just omit the extra ones), but anything
# else is an error in the schematic or in the names.
#
# The order of the inputs of a gate doesn't matter, so two gates in parallel
# are the same even if they are wired differently.
sub canonical {
  local($code) = @_;
  local(@group, $n);
  $code =~ s/\s+//g;
  local($lh, $rh) = split(/=/, $code, 2);
  $rh =~ s/;$//;
  while ($rh =~ s/[(]([^()]*)[)]/<@{[scalar @group]}>/) {
    push(@group, &sorted($1));
  }
  $rh = &sorted($rh);
  1 while $rh =~ s/<(\d+)>/($group[$1])/;
  return "$lh=$rh";
}

sub sorted {
  local($exp) = @_;
  # Put back any inner groups first, so that the sort sees the same text.
  $exp =~ s/<(\d+)>/{$group[$1]}/g;
  local(@xor) = &split_top('$', $exp);
  foreach (@xor) {
    local(@or) = &split_top('#', $_);
    foreach (@or) {
      $_ = join("&", sort(&split_top('&', $_)));
    }
    $_ = join("#", sort @or);
  }
  return join("\$", sort @xor);
}

# Split on an operator, but not inside of {}.
sub split_top {
  local($operator, $exp) = @_;
  local(@part, $depth) = ("");
  foreach $char (split(//, $exp)) {
    $depth++ if $char eq "{";
    $depth-- if $char eq "}";
    if ($char eq $operator && !$depth) {
      push(@part, "");
    } else {
      $part[-1] .= $char;
    }
  }
  return @part;
}

%drives = %drivers = %flop = %high = ();
while ($qcode =~ /(?:^|;\r\n|[*]\/\r\n)!?([\w.]+)\s*=([^;]*);/g) {
  # Count them, but don't count a +3V more than once.
  local($name, $code) = ($1, $2);
  pos($qcode) -= 1;
  if ($name =~ /^(\w+)[.](\w+)$/) {
    ($name, $code) = ($1, $2);
    next unless $code =~ /^(d|t|j|l)$/; # One of these per flip-flop
    $flop{$name} = 1;
  }
  $drivers{$name}++ unless $code eq " 'b'1" && $high{$name}++;
}
$dumped = "";
foreach $line (split(/(?<=;)\r\n/, $qcode)) {
  if ($line =~ m:^((\s|/[*].*?[*]/)*)!?([\w.]+)\s*=:s) {
    ($lh, $code) = ($3, substr($line, length($1)));
    # The +3V output of a module is just a pull-up, if anything else is
    # driving the signal.  (It might be an option, with the pull-up for
    # when it isn't installed.)
    if ($code =~ /= 'b'1;$/ && $drivers{$lh} > 1) {
      $line = $1;
      $line =~ s/\r\n$//;
      $dumped .= "$line\r\n" if $line =~ /\S/;
      next;
    }
    if (defined $drives{$lh}) {
      if (&canonical($drives{$lh}) eq &canonical($code)) {
        $line = $1;
        $line =~ s/\r\n$//;
        $dumped .= "$line\r\n" if $line =~ /\S/;
        next;
      }
      warn "error: $lh has more than one driver\n";
      $status = 1;
    }
    if ($flop{$lh} && !defined $drives{$lh}) {
      warn "error: $lh has more than one driver\n";
      $status = 1;
    }
    $drives{$lh} = $code;
  }
  $dumped .= "$line\r\n";
}

# Dump all the saved up code.
print $dumped;

exit $status;
