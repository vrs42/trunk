#!/usr/bin/perl

# Read CUPL source and emit equivalent Verilog.

#
# Edit History:
# 12/15/2026
#   Comments can have statements in them, or be more than one to a line.
#   Understands .ce, .l and .le, and .oe on a flip-flop.
#   An inverted clock that isn't just a signal no longer loses part of
#   its equation.
#   A flip-flop on a pin is "output reg", since "inout reg" isn't legal.
#   Pins that nothing uses are left out of the module (this was in the
#   BM8L version).
#   Signals without a "node" statement get declared.
#   CUPL XOR is the lowest priority, but Verilog OR is lower.  Parentheses
#   are added where that matters.
# 10/23/2021
#   Fixed a missing "&" in the operator check for whether negation
#   must include parenthesis around the negated subexpression.
#   Fixed a problem with input statements more than a single line long.
#   Introduced a regression, where bogus text is injected in the output,
#   related to the interaction of the searches for "*/" and ";".
# 10/22/2021
#   Fixed a missing assignment for "T" style flops which do not have
#   an asynchronous component.
# 10/15/2021
#   Fixed a missing "|" in the operator check for whether negation
#   must include parenthesis around the negated subexpression.
#
#$edebug = 1;
open(INPUT, $ARGV[0]) || die "$ARGV[0]: $!";

#
# Split the source into statements and comments.  Each entry in @items has
# the text of a statement, or a comment with the leading "/*".
#
$l = "";
@items = ();
while (<INPUT>) {
  s/\r//g;
  y/A-Z/a-z/; # Kludge monocase for now
  # For now, just ignore compiler directives.
  next if /^\$[a-z]/;
  $l .= $_;
  while ($l =~ /\S/) {
    if ($l =~ s:^\s*(/[*].*?[*]/)::s) {
      push(@items, $1);
    } elsif ($l =~ m:^[^;]*/[*]:) {
      # There's a comment inside of a statement, or an incomplete one.
      last unless $l =~ s:/[*].*?[*]/: :s;
    } elsif ($l =~ s/^([^;]*);//) {
      $s = $1;
      $s =~ s/\n/ /g;
      $s =~ s/^\s*//g;
      push(@items, $s) if $s =~ /\S/;
    } else {
      last; # Incomplete statement
    }
  }
}
die "$ARGV[0]: unexpected end of file in: $l\n" if $l =~ /\S/;

#
# First, a pass that looks for assignments.
# Note what's written, what's read, and which 
# sequential modifiers got used.
%isin = %isout = %islatch = ();
%known = map {$_ => 1} qw(d t j k ck ce ar ap oe l le);
foreach $item (@items) {
    $s = $item;
    next if $s =~ m:^/[*]:;
    #
    # We have a whole statement.
    #
    # Parse pin designations, which otherwise look like
    # an assignment.  Just ignoring them for this pass.
    next if $s =~ /^pin\s+(\d*)\s*=\s*(\S*)\s*$/i;
    next if $s =~ /^property\s/;
    #
    # Maybe it's an assignment!
    if ($s =~ s/(\S+)\s+=\s*(.*)$//i) {
      ($lh, $rh) = ($1, $2);
      # Check $lh for inversion.
      $rh = "!($rh)" if $lh =~ s/^!//;
      # We use the expression rewrite code to
      # note which nets are read.
      $indent = "assign $lh = "; $indent =~ s/./ /g;
#warn "$lh: $rh" if $lh eq 'skip';
#warn "$lh: $rh" if $lh eq 'rx7';
      $rh = &unparen(&expression($indent));
#warn "$lh: $rh" if $lh eq 'rx7';
#die "$lh: $rh" if $lh eq 'skip';
      # Check $lh for a qualifier.
      if ($lh =~ /^(.*)[.](.*)$/) {
        ($out, $in) = ($1, $2);
        $isout{$out} = 1;
        $ldone{$out} = 0;
        # Try not to remember constant zeroes for .ar and .ap
        next if ($in =~ /^a[pr]$/) && ($rh eq "1'b0");
        die "Unsupported qualifier: $lh\n" unless $known{$in};
        $islatch{$out} .= "$in ";
      } else {
        $isout{$lh} = 1;
      }
      # Remember all assignments in case ".oe" occurs later.
      $assign{$lh} = $rh;
    }
}

#
# Extract the sensitivity list from some expressions.
sub events {
  local($events) = join(" ", @_);
  $events =~ s/\d+'b[01]+//g;
  $events =~ s/[()&|^~?:]//g;
  $events =~ s/^\s+//g;
  $events =~ s/\s+$//g;
  local(%seen);
  return join(", ", grep {!$seen{$_}++} split(/\s+/, $events));
}

#
# A signal that's a flip-flop (or a latch) as opposed to just an equation.
sub isflop {
  local($signal) = @_;
  return defined $islatch{$signal} && $islatch{$signal} ne "oe ";
}

#
# If a flip-flop also has an output enable, the flop needs a separate name.
sub flop {
  local($signal) = @_;
  return $signal unless defined $assign{"$signal.oe"};
  return "${signal}_q";
}

#
# Output the module declaration, and the declarations for all the signals.
sub header {
  local($pin, $node, $out);
  # Pins that only connect to something which isn't logic aren't used.
  @iface = grep {
    warn "No reference for $_\n" unless $isin{$_} || $isout{$_};
    $isin{$_} || $isout{$_};
  } @iface;
  print "module $module (", join(", ", @iface), ");\n";
  foreach $pin (@iface) {
    $declared{$pin} = 1;
    if (!defined $isout{$pin}) {
      print "input $pin;\n";
    } elsif (&isflop($pin)) {
      if (defined $assign{"$pin.oe"}) {
        print "inout $pin;\n";
        print "reg ${pin}_q;\n";
      } else {
        print "output reg $pin;\n";
      }
    } elsif (defined $isin{$pin}) {
      print "inout $pin;\n";
    } else {
      print "output $pin;\n";
    }
  }
  print "\n";
  foreach $out (sort keys %islatch) {
    next if defined $assign{"$out.le"} || $assign{"$out.ck"} =~ /^1'b/;
    print "reg ${out}_m;\n" if (defined $assign{"$out.ap"}) || (defined $assign{"$out.ar"});
  }
  print "\n";
  # Not everything that gets assigned has a node statement.
  foreach $node (@nodes, sort keys %isout) {
    next if $declared{$node}++;
    if (&isflop($node)) {
      print "wire $node;\n" if defined $assign{"$node.oe"};
      print "reg ", &flop($node), ";\n";
    } else {
      print "wire $node;\n";
    }
  }
}

#
# Now begin translation in earnest.
@iface = ();
@nodes = ();
%declared = ();
$header = 0;
foreach $item (@items) {
    $s = $item;
    if ($s =~ m:^/[*]:) {
      # Rewrite the comment and output it
      $c = $s;
      $c =~ s?\n?\n//?g;
      $c =~ s?/[*]?//?;
      $c =~ s?[*]/$??;
      print "$c\n";
      next;
    }
    #
    # We have a whole statement.
    #
    # Remember the module name.
    if ($s =~ s/^Name\s+(\S+)\s*$//i) {
      $module = $1;
      $module =~ s/\W/_/g;
      open(PINMAP, ">$module.pins") || die "$module.pins: $!";
      next;
    }
    #
    # Ignore various other fluff.
    # It might be better to convert these to comments?
    next if $s =~ s/^PartNo\s+(\S+)\s*$//i;
    next if $s =~ s/^Date\s+(\S+)\s*$//i;
    next if $s =~ s/^Revision\s+(\S+)\s*$//i;
    next if $s =~ s/^Designer\s+(.+)$//i;
    next if $s =~ s/^Company\s+(.+)$//i;
    next if $s =~ s/^Assembly\s+(\S+)\s*$//i;
    next if $s =~ s/^Location\s+(\S+)\s*$//i;
    next if $s =~ s/^Device\s+(\S+)\s*$//i;
    next if $s =~ s/^property\s+(.+)$//i;
    #
    # Parse pin designations, for the interface list.
    if ($s =~ s/^pin\s+(\d*)\s*=\s*(\S*)\s*$//i) {
      ($pad, $net) = ($1, $2);
      push(@iface, $net);
      # M8340.pins:
      #   set_location_assignment PIN_$pad -to $net
      print PINMAP "set_location_assignment PIN_$pad -to $net\n" if $pad ne "";
      next;
    }
    #
    # Parse node designations.  Just remember them until after
    # the module declaration is emitted.
    if ($s =~ s/^node\s+(.*\S)\s*$//i) {
      push(@nodes, split(/\s*,\s*/, $1));
      next;
    }
    #
    # Maybe it's an assignment!  The first assignment triggers
    # output of the module declaration, as well as the saved up nodes.
#warn "as:$s\n";
    if ($s =~ s/(\S+)\s+=\s*(.*)$//i) {
      ($lh, $rh) = ($1, $2);
      &header unless $header++;
#warn "Got $lh = $rh";
      # Check $lh for inversion.
      $rh = "!($rh)" if $lh =~ s/^!//;
      # Check $lh for a qualifier.
      if ($lh =~ /^(.*)[.](.*)$/) {
        ($out, $in) = ($1, $2);
        next if $ldone{$out};
        # To map a qualified assignment, it is necessary to know 
        # which qualifiers were actually used.  These were all 
        # remembered in the previous pass.
        if ($islatch{$out} eq "oe ") {
          # Output enables are relatively easy.
          $t1 = "~($assign{$lh})"; $t1 =~ s/\s*//g;
          $t2 = $assign{$out}; $t2 =~ s/\s*//g;
          $assign{$out} = "1'b0" if $t1 eq $t2;
          $indent = "assign $out = "; $indent =~ s/./ /g;
          $rh = &unparen(&expression($indent));
          $rh =~ s/\b$out\b/($assign{$out})/g;
          $rh .= " " if $rh =~ m:'b[01]+$:;
          print "assign $out = $rh? $assign{$out}: 1'bz;\n";
          $ldone{$out} = 1;
          next;
        }
        $q = &flop($out);
        ($ck, $ce, $ar, $ap) = map {$assign{"$out.$_"}} qw(ck ce ar ap);
        # What does it do if it isn't reset or preset?
        if (defined $assign{"$out.le"}) {
          # It's a transparent latch.
          $dexp = $assign{"$out.l"};
          die "no $out.l\n" unless defined $dexp;
        } elsif (defined $assign{"$out.d"}) {
          $dexp = $assign{"$out.d"};
        } elsif (defined $assign{"$out.t"}) {
          $dexp = $assign{"$out.t"} . "? ~$q: $q";
          # Optimize a common case for readability.
          $dexp = "~$q" if ($assign{"$out.t"} eq "1'b1");
        } else {
          ($j, $k) = ($assign{"$out.j"}, $assign{"$out.k"});
          die "no $out.j\n" unless defined $j;
          die "no $out.k\n" unless defined $k;
          ($set, $hold) = ("$k? ~$q: 1'b1", "$k? 1'b0: $q");
          ($set, $hold) = ("~$q", "1'b0") if $k eq "1'b1";
          ($set, $hold) = ("1'b1", $q) if $k eq "1'b0";
          $dexp = "$j? ($set) : ($hold)";
          $dexp = "$j? $set: $hold" if $k =~ /^1'b/;
          $dexp = $set if $j eq "1'b1";
          $dexp = $hold if $j eq "1'b0";
          # Wired together, it toggles.  With opposite inputs, it's a D flop.
          $dexp = "$j? ~$q: $q" if $j eq $k && $j !~ /'/;
          $dexp = $j if $j eq &negate($k) && $j !~ /'/;
        }
        $kinds = () = $islatch{$out} =~ /\b(d|t|j|l)\b/g;
        die "$out is more than one kind of flip-flop\n" if $kinds > 1;
        $dexp = "$ce? ($dexp) : $q" if defined $ce && $ce ne "1'b1";
        $dexp =~ s/('b[01]+)[?]/$1 ?/g; # "?" is also a digit!
        # With the reset or preset always on, it's just a constant.
        if ((defined $ar && $ar eq "1'b1") || (!defined $ar && defined $ap && $ap eq "1'b1")) {
          print "initial $q = ", defined $ar? "1'b0": "1'b1", ";\n";
          print "assign $out = ", $assign{"$out.oe"}, " ? $q: 1'bz;\n" if $q ne $out;
          $ldone{$out} = 1;
          next;
        }
        # Anything that's read.
        @read = ();
        push(@read, $ar) if defined $ar;
        push(@read, $ap) if defined $ap;
        if (defined $assign{"$out.le"}) {
          $le = $assign{"$out.le"};
          print "always @(", &events($le, @read, $dexp), ")\n";
          &resets($q);
          print "  if ($le) begin\n";
          print "    $q <= $dexp;\n";
          print "  end\n";
        } elsif (@read && $ck =~ /^1'b/) {
          # Without a clock, all it does is set and reset.
          print "always @(", &events(@read), ")\n";
          &resets($q, 1);
        } elsif (@read) {
          # It's a FF with async preset, clear, or both.
          # Model it as master-slave latches:
          #   if out.ar then out_m = 0 else
          #   if out.ap then out_m = 1 else
          #   if !out.ck then out_m = out.d;
          #   if out.ar then out = 0 else
          #   if out.ap then out = 1 else
          #   if out.ck then out = out_m;
          die "no $out.ck\n" unless defined $ck;
          @data = map {$assign{"$out.$_"}} grep {defined $assign{"$out.$_"}} qw(ce d j k t);
          push(@data, $q) if $dexp =~ /\b$q\b/;
          print "always @(", &events($ck, @read, @data), ")\n";
          &resets("${out}_m");
          print "  if (", &negate($ck), ") begin\n";
          print "    ${out}_m <= $dexp;\n";
          print "  end\n";
          print "always @(", &events($ck, @read, "${out}_m"), ")\n";
          &resets($q);
          print "  if ($ck) begin\n";
          print "    $q <= ${out}_m;\n";
          print "  end\n";
        } else {
          # It's a FF without async component.
          #   always @(posedge out.ck) out = out.d;
          die "no $out.ck\n" unless defined $ck;
          if ($ck =~ /^1'b/) {
            print "// $out never changes, since it has no clock.\n";
            $ldone{$out} = 1;
            next;
          }
          if ($ck =~ /^~(\w+)$/) {
            print "always @(negedge $1)\n";
          } elsif ($ck =~ /^\w+$/) {
            print "always @(posedge $ck)\n";
          } else {
            print "wire ${out}_ck = $ck;\n";
            print "always @(posedge ${out}_ck)\n";
            $ck = "${out}_ck";
          }
          print "  if ($ck) begin\n";
          print "    $q <= $dexp;\n";
          print "  end\n";
        }
        print "assign $out = ", $assign{"$out.oe"}, " ? $q: 1'bz;\n" if $q ne $out;
        $ldone{$out} = 1;
      } else {
        # Simple assignment.  Rewrite $rh
        # and emit an assignment.
        if (&isflop($lh)) {
          die "$lh is both a flip-flop and an equation\n";
        }
        next if defined $islatch{$lh};
        $indent = "assign $lh = "; $indent =~ s/./ /g;
        $rh = &unparen(&expression($indent));
        print "assign $lh = $rh;\n";
      }
      next;
    }
    die "Unrecognized statement: $s\n";
}
&header unless $header++;
print "endmodule\n";

# Emit the reset and preset for a flip-flop (or latch).  There's nothing
# after them if $last is set.
sub resets {
  local($q, $last) = @_;
  if (defined $ar) {
    print "  if ($ar) begin\n";
    print "    $q <= 1'b0;\n";
    print $last && !defined $ap? "  end\n": "  end else\n";
  }
  if (defined $ap) {
    print "  if ($ap) begin\n";
    print "    $q <= 1'b1;\n";
    print $last? "  end\n": "  end else\n";
  }
}

#
# Expression parser/translator follows.
# We also do simple constant folding here.
#

# Remove parentheses around the whole expression.
sub unparen {
  local($exp) = @_;
  $exp =~ s/^[(](.*)[)]$/$1/s if $exp =~ /^([(]([^()]++|(?1))*[)])$/;
  return $exp;
}

# In CUPL, XOR is the lowest priority.  In Verilog, OR is lower, so an
# operand with an OR that isn't already in parentheses needs them.
sub xorarg {
  local($arg) = @_;
  local($bare) = $arg;
  1 while $bare =~ s/[(][^()]*[)]//g;
  return $bare =~ /[|]/? "($arg)": $arg;
}

# Negate an expression, which may be more than a single term.
sub negate {
  local($exp) = @_;
  $exp = "($exp)" if $exp =~ /[|&^]/;
  $exp = "~$exp";
  $exp =~ s/^~~//;
  return $exp;
}

$edebug = 0;
sub term {
  local($indent) = @_;
  local($term);
  # The term is a number, identifier or a parenthesised expression.
  if ($rh =~ s/^\s*[(]//) {
    $term = &expression("$indent ");
    warn "term: expression returned: ($term)\n" if $edebug;
    # If it's a single thing (or its inverse), skip the parentheses.
    if ($term =~ /[|&~*^+]/ && $term !~ /^~*(\w+|([(]([^()]++|(?2))*[)]))$/) {
      $term = "($term)";
    }
    $rh =~ s/^[)]//;
  } else {
    $rh =~ s/^\s*([^!&#\$)(\s;]+)\s*// || die "Syntax error in: $s$rh\n";
    $term = $1;
    $term = length($1) . "'b$1" if $term =~ /^'b'(.*)$/;
    $isin{$term} = 1;
#warn "input: $term\n";
  }
  return $term;
}

sub nterm {
  local($indent) = @_;
  # The nterm is a term or a negated nterm.
  if ($rh =~ s/^\s*[!]\s*//) {
    local($nterm) = "~" . &nterm("$indent ");
    $nterm =~ s/^~~//;
    $nterm =~ s/^~1'b0\b/1'b1/;
    $nterm =~ s/^~1'b1\b/1'b0/;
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
    next unless /^~*(\w+|([(]([^()]++|(?2))*[)]))$/;
    $other = /^~(.*)$/s? $1: "~$_";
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
  return &combine(" & ", "1'b1", "1'b0", @operand);
}

sub orterm {
  local($indent) = @_;
  local(@operand) = (&pterm($indent));
  # A orterm is an pterm possibly followed by "#" and more pterms.
  while ($rh =~ s/^\s*[#]\s*//) {
    push(@operand, &pterm("$indent  "));
  }
  return &combine("\n$indent | ", "1'b0", "1'b1", @operand);
}

sub expression {
  local($indent) = @_;
  local($lo) = &orterm($indent);
  local($ro);
  # An expression is an orterm possibly followed by "$" and more orterms.
  while ($rh =~ s/^\s*\$\s*//) {
    $ro = &orterm("$indent  ");
    warn "expression: lo: $lo, ro: $ro\n" if $edebug;
    if ($lo eq "1'b0") {
      # $ro is the result.
      $lo = $ro;
    } elsif ($lo eq "1'b1") {
      # !$ro is the result.
      $lo = &negate($ro);
    } elsif ($ro eq "1'b0") {
      # $ro does not affect the result.
    } elsif ($ro eq "1'b1") {
      # !$lo is the result.
      $lo = &negate($lo);
    } else {
      # Both $lo and $ro affect the result.
      $lo = &xorarg($lo) . "\n$indent ^ " . &xorarg($ro);
    }
  }
  return $lo;
}
