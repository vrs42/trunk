#!/usr/bin/perl

$supply{"vcc"} = 1;
$supply{"gnd"} = 1;

#
# Synopsis:
#   All pins are used for both input and output,
#   with these exceptions:
#
# SINGLE:
# t1      input   2
# 
# LARGER:
# bt1     output  2
# cb1     output  4
# cb2     output  2
# ce2     input   5
# cj2     input   5
# cl1     output  15
# cm1     output  2
# cp1     output  14
# cr2     output  2
# db2     output  7
# dd1     output  3
# dd2     output  2
# de1     output  3
# de2     output  2
# dh1     output  4
# dh2     output  2
# dj1     output  4
# dm2     output  1
# dp2     output  2
# ds2     output  1
#
# Only t1, ce2, and cj2 may be safely assigned to input-only
# pins.
#

#
# Read the pins.txt file, mapping the pins of u$1.
#
foreach $ARGV (@ARGV) {
  next unless -d $ARGV;
  next if $ARGV =~ /^no/;
  $pinfile = "$ARGV/${ARGV}pins.txt";
  $verilog = "$ARGV/$ARGV.v";
  open(INPUT, $pinfile) || die "$pinfile: $!";
  while (<INPUT>) {
    last if /^u\$[123458]\s/i;
    last if /^edge[12348\$]*\s/i;
    last if /^omnibus\s/i;
    last if /^a\s/i && ($ARGV !~ /M8650D/);
  }
  die "$ARGV Didn't find U\$1 or U\$2"
    unless s/^u\$[123458]//i
        || s/^edge[12348\$]*//i
        || s/^omnibus//i
        || s/^a//i;
  do {
    y/A-Z/a-z/;
    ($_, $pin, $_, $dir, $signal) = split(/\s+/, $_);
    # BUGBUG: $dir is useless; always either "i/o" or "pas".
    # As a result we have to find the verilog file and read it.
#warn "$ARGV: $pin $dir\n" unless $pin =~ /^[a-z]./;
    if ((defined $signal) && ($signal ne "***")) {
      $signal =~ s/\$(\d+)/_t_\1x/;
      $signal =~ s/=/_eq_/;
      $signal =~ s/^[-+]/n/;
      $signal =~ s/[ns]\$\d+/n_t_\1x/;
      $signal =~ s/!(.*)/\1_l/;
#warn "$signal $pin\n";
      $signal{$signal} = $pin;
    }
    $_ = <INPUT>;
  } while (/./);
  # Now, for each signal, figure out a direction.
  open(INPUT, $verilog) || do {
    warn "$verilog: $!";
    next;
  };
  while (<INPUT>) {
    next unless s/^(input)\s+//
             || s/^(output)\s+//
             || s/^(inout)\s+//;
    $dir = $1;
    $dir = "output" if $dir eq "inout";
#warn "got here $dir";
    chop;
    s:[#/].*::;
    s/[ ;]//g;
    @signals = split(/,/, $_);
#warn "got there: @signals";
    foreach $signal (@signals) {
#     print "$ARGV $signal{$signal} $dir # $signal\n" if defined $signal{$signal};
      $count{"$signal{$signal};$dir"}++
        if defined $signal{$signal};
      next;
    }
  }
  undef %signal;
}

print "SINGLE:\n";
foreach $key (sort keys %count) {
  next if $key =~ /^...;/;
  $k = $key;
  $k =~ s/;/\t/;
($pin, $dir) = split(/\t/, $k);
#print "pin $pin: ", $count{"$pin;input"}, " ", $count{"$pin;output"}, "\n";
next if $count{"$pin;input"} && $count{"$pin;output"};
  print "$k\t$count{$key}\n";
}

print "\nLARGER:\n";
foreach $key (sort keys %count) {
  next unless $key =~ /^...;/;
  $k = $key;
  $k =~ s/;/\t/;
($pin, $dir) = split(/\t/, $k);
next if $count{"$pin;input"} && $count{"$pin;output"};
  print "$k\t$count{$key}\n";
}
exit 0;
