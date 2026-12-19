#!/usr/bin/perl

#
# Read in CUPL, and output a simpler version.
# In particular, remove signals which just copy 
# or invert their input.
# Edit History:
# 12/15/2026
#   Constants are folded into the equations that use them, and it all gets
#   repeated until there's nothing left to simplify.  (It used to take two
#   runs.  A second one does no harm, but isn't needed.)
#   Don't rename a flip-flop to an inverted signal or a constant, and
#   don't remove signals with an output enable.
#   Follow chains of copies to the end, so the result no longer depends on
#   the (random) order of the keys in a hash.
#   Keep inverters that are wired in a loop, since those are a latch.
#   A net named "b" no longer damages constants like 'b'1.
#
$file = shift @ARGV;

#
# Read in CPLD pin assignments, if any.
#
%pads = ();
if (open(INPUT, "pld-pins.txt")) {
  while (<INPUT>) {
    y/[A-Z]/[a-z]/;
    s/[-]/_/g;
    s/[+]/_or_/g;
    s/n[\$](\d+)/n_t_$1x/g;
    s/!(\w+)/$1_low/;
    # Each line is expected to bind a pin.
    next unless /^\S*\s+(\d+)\s+(\S+)\s+(\S+)\s+(\S+)/;
    ($pad, $pin, $dir, $net) = ($1, $2, $3, $4);
#warn "Got net $net on pad $pad\n";
    $pads{$net} = $pad;
  }
}

#
# Split the file into comments, directives, and statements.  Each keeps the
# white space in front of it.
#
open(INPUT, $file) || die "$file: $!";
{ local($/); $_ = <INPUT>; }
@items = ();
while (/\G(\s*\/[*].*?[*]\/|\s*^[\$][A-Za-z][^\n]*|[^;]*?;)/gcms) {
  push(@items, $1);
}
$rest = substr($_, pos($_) || 0);

#
# Simplify it until that doesn't change anything.
#
%removed = ();
for ($pass = 1; $pass < 100; $pass++) {
  &scan;
  $changed = 0;
  foreach $item (@items) {
    $old = $item;
    &rewrite;
    $changed = 1 if $item ne $old;
  }
  @items = grep {$_ ne ""} @items;
  last unless $changed;
}

#
# Insert a pad mapping, if any, and output the result.
#
foreach $item (@items) {
  if ($item =~ /^\s*pin\s+\d*\s*=\s*!*([\w]+)\s*;/) {
    $net = $1;
    $item =~ s/\s+\d*\s*=/ $pads{$net} =/ if defined $pads{$net};
  }
  print $item;
}
print $rest;
$removed = scalar(keys %removed);
warn "$removed signals were removed:\n";
foreach $lh (sort keys %removed) {
  warn "  $lh: $removed{$lh}\n";
}
exit 0;

#
# Find the simple assignments, and decide which signals to remove.
#
sub scan {
  %map = %pin = %latch = %enable = %constant = ();
  #
  # Find the signals which have something more than an equation.
  foreach $item (@items) {
    next unless $item =~ /^\s*!*(\w+)[.](\w+)\s*=/;
    $latch{$1} = 1;
    $enable{$1} = 1 if $2 eq "oe";
  }
  foreach (@items) {
    if (/^\s*pin\s+\d*\s*=\s*!*([\w]+)\s*;/) {
      # Can't easily elide latch outputs or pins.
      $pin{$1} = 1;
      next;
    }
    if (/^\s*(\w+)[.]/) {
      # Can't easily elide latch outputs or pins.
      $pin{$1} = 1;
      next;
    }
    next unless /^\s*([\w!]+)\s*=\s*([\w!']+)\s*;/;
    ($lh, $rh) = ($1, $2);
    # A +3V that goes to a pin has to stay, but its users can be simplified.
    $constant{$lh} = $rh if $lh =~ /^n3v/ && $rh eq "'b'1" && $pin{$lh} && !$enable{$lh};
    if ($rh =~ /^!*(n_t_|gdollar|\w+__\d+$)/) {
      # Prefer named signal to unnamed.
      ($lh, $rh) = ($rh, $lh) unless $lh =~ /^!*(n_t_|gdollar|\w+__\d+$)/;
    }
    if ($lh =~ s/!//) {
      $rh = "!$rh";
      $rh =~ s/!!//;
      $rh = "'b'0" if $rh eq "!'b'1";
      $rh = "'b'1" if $rh eq "!'b'0";
    }
    next if $pin{$lh};
    next if $enable{$lh}; # Not equal to its input when disabled.
    next if $latch{$lh} && $rh =~ /[!']/; # There's no such thing as "!q.d".
    next if $lh =~ /'/;
    $map{$lh} = $rh;
  }
  #
  # Where a signal is mapped to one which is itself mapped, go directly to the
  # final one.  If that leads back to the start, we've found a loop, which is
  # a latch, so all of it has to stay.
  foreach $lh (sort keys %map) {
    %seen = ($lh, 1);
    $rh = $map{$lh};
    while ($rh =~ /^(!*)(\w+)$/ && defined $map{$2}) {
      ($not, $next) = ($1, $2);
      if ($seen{$next}++) {
        warn "warning: $lh is part of a loop\n" unless $warned{$lh}++;
        delete @map{keys %seen};
        last;
      }
      $rh = "$not$map{$next}";
      $rh =~ s/!!//g;
    }
    $map{$lh} = $rh if defined $map{$lh};
  }
  @removed{keys %map} = values %map;
}

#
# Apply all that to $item.  It's set to nothing if it isn't needed any more.
#
sub rewrite {
  return if $item =~ /^\s*[\$]/;
  # Elide declarations for mapped signals.
  if ($item =~ /^(\s*)node\s+([^;]*?)\s*;/) {
    local($white, @nodes) = ($1, split(/\s*,\s*/, $2));
    return if @nodes == 1 && !defined $map{$nodes[0]};
    $item = join("", map {"${white}node $_;"} grep {!defined $map{$_}} @nodes);
    return;
  }
  # Perform each mapping.
  $item =~ s/(?<!')\b(\w+)\b/defined $map{$1}? $map{$1}: $1/ge;
  $item =~ s/!!//g; # Remove double negations.
  # A constant that was a signal doesn't need its equation any more.
  if ($item =~ /^\s*!?'b'[01]\s*=/) {
    $item = "";
    return;
  }
  return unless $item =~ /^(\s*)(!?)([\w.]+)(\s*=\s*)(.*);$/s;
  local($white, $not, $lh, $equal, $rh) = ($1, $2, $3, $4, $5);
  return if $lh eq 'pin' || $lh =~ /^property/;
  $rh =~ s/(?<!')\b(\w+)\b/defined $constant{$1}? $constant{$1}: $1/ge;
  # Fold the constants, but leave it the way it was if that does nothing.
  local($text) = $rh;
  local($folded) = &unparen(&expression(" " x (length("$not$lh") + 1)));
  local($a, $b) = ($text, $folded);
  $a =~ s/\s+//g;
  $b =~ s/\s+//g;
  if ($a ne $b) {
    $text = $folded;
    $text =~ s/\r?\n/\r\n/g;
  }
  # "!a = 'b'0" is easier to read as "a = 'b'1".
  if ($not && $text =~ /^'b'([01])$/) {
    $text = "'b'" . (1 - $1);
    $not = "";
  }
  # Detect and remove resultant tautologies.
  if ("$not$lh" eq $text) {
    $item = "";
    return;
  }
  # A reset or preset that never happens.
  if ($lh =~ /[.]a[rp]$/ && $text eq "'b'0") {
    $item = "";
    return;
  }
  $item = "$white$not$lh$equal$text;";
}

# Remove parentheses around the whole expression.
sub unparen {
  local($exp) = @_;
  $exp =~ s/^[(](.*)[)]$/$1/s if $exp =~ /^([(]([^()]++|(?1))*[)])$/;
  return $exp;
}

#
# The expression simplifier is the same as the one in topld.pl.
#
sub term {
  local($indent) = @_;
  local($term);
  # The term is an identifier or a parenthesised expression.
  if ($rh =~ s/^\s*[(]//) {
    $term = &expression("$indent ");
    # If it's a single thing (or its inverse), skip the parentheses.
    if ($term =~ /[!&\$#]/ && $term !~ /^!*(\w+|([(]([^()]++|(?2))*[)]))$/) {
      $term = "($term)";
    }
    $rh =~ s/^[)]//;
  } else {
    if ($rh =~ s/^\s*([^!&#\$)\s;]+)\s*//) {
      $term = $1;
    } else {
      die "syntax error in: $item\n";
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

