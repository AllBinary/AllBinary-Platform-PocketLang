#!/usr/bin/env bash

# Own converter and runtime (2026-12): the PocketLang files now come from the PocketLang converter's own XSL (converter/pocketlang),
# not from the Goose output translated as said below, and the runtime class files in workpocketlang J2SEForPocketLangLibraryPocketLangM are
# PocketLang source (the Goose route that first made them is retired: planned_language_build/pocketlang/retired_goose_route).
# Checks the PocketLang files the PocketLang converter generated. The PocketLang files were once the Goose converter's output
# translated to PocketLang, so a project is one program like Goose: the hand written runtime, the PocketLang sources of
# the dependencies (META-INF/pocketlang/src of their jars) and this project are copied to one tree and
# PocketLangProgramGenerator writes jprogram.pk (class ids, every file, method dispatchers, field accessors, and stubs for
# classes of dependencies Maven does not add, which are reported). PocketLang compiles a module whole (a syntax error or
# a name no scope defines is a compile error, exit 2) but counts arguments only when a call runs and allows 256 globals
# per module, so the generator checks the program statically (missing classes, unresolved members, undefined
# functions, argument counts, undeclared names, shadowed globals, limits, literal keys, duplicate functions, reserved
# names, syntax) and lowers it (every function an element of the list jf, every global of a file one of jg). Then
# pocket.exe runs the program: the compile of the whole program, the runtime setup and every static initializer (a
# runtime error is an "Error: " line and exit 3), then "PocketLang program initialized". An error line, a missing
# "PocketLang program initialized" line, a nonzero exit or the timeout (exit 124) fails the module. A Java exception a
# static initializer leaves is reported ("PocketLang static initializer X left exception Y") and reset, not a failure (as
# GNU Awk and the other Tier 3 languages: microemu Alert, List, DateField, Launcher and PushRegistry throw without a
# device); the generator drops a later function that differs only in its p_/l_ names ("same function defined twice").
# Check strength (PocketLang integration s1, 2026-12-10, Teal/C3 standard): the generator prints "PocketLang static
# initializers to run: N key K" (K is new for every generation) and the program's last two lines are "PocketLang run key: K"
# and "PocketLang static initializers run: N (L left an exception)"; the module fails unless the run's last two non-empty
# lines are exactly those with the generator's N and K and L equals the number of "left exception" reports (an initializer
# that prints copies of the check lines and exits does not pass). java's and pocket.exe's CR LF are removed first (the
# poms' Cygwin bash keeps the CR in $(...)).
# This project's sources are written to <output>/src.
# Arguments: source_dir output_dir object_dir dependency_dir runtime_dir compiler "flags" artifactId fail_on_error
# compiler: pocket.exe (POCKETLANG_EXE in the environment overrides it); flags: the run's timeout in seconds
# Nothing is deleted: the build writes into a fresh target folder; the short copy of the tree is a new
# /tmp/pocketlang_trees folder for each build.

set -uo pipefail

export PATH="/usr/local/bin:/usr/bin:/bin:$PATH"
export LC_ALL=C

source_dir="$(cygpath -u "$1")"
output_dir="$(cygpath -u "$2")"
object_dir="$(cygpath -u "$3")"
dependency_dir="$(cygpath -u "$4")"
runtime_dir="$(cygpath -u "$5")"
compiler="$(cygpath -u "${POCKETLANG_EXE:-$6}")"
read -r -a compiler_flags <<< "$7"
artifact="$8"
fail_on_error="${9:-true}"
run_seconds="${compiler_flags[0]:-600}"
generator="G:/mnt/bc/mydev/work/allbinary_src/JavaAsXmlToLanguageLibraryM/src/main/java/org/allbinary/converter/pocketlang/PocketLangProgramGenerator.java"

if [ ! -d "$source_dir" ]; then
    echo "No PocketLang sources: $source_dir"
    exit 0
fi
tree="$object_dir/tree"
mkdir -p "$output_dir/src" "$output_dir/modules/$artifact" "$tree"
cp -R "$source_dir/." "$output_dir/src/"
# The sources again under modules/<artifactId>: all dependency jars are unpacked into one folder, so a class two modules
# have (a platform variant and its No*/Null*/None* stub) is only told apart there
cp -R "$source_dir/." "$output_dir/modules/$artifact/"
cp -R "$runtime_dir/." "$tree/"
if [ -d "$dependency_dir/src" ]; then
    cp -R "$dependency_dir/src/." "$tree/"
fi
# A file more dependency modules have: the one of a module that is not a No*/Null*/None* stub, else the one with more
# functions (a superset satisfies code written against the smaller one), as for Goose; the functions it lacks are added
# from the other files of the class (PocketLang integration s1)
if [ -d "$dependency_dir/modules" ]; then
    perl -e '
        use strict;
        my ($modules, $target) = @ARGV;
        my %candidates;
        opendir(my $dir, $modules) or exit 0;
        my @names = sort grep { !/^\./ && -d "$modules/$_" } readdir($dir);
        closedir($dir);
        for my $module (@names) {
            my @stack = ("");
            while (@stack) {
                my $relative = shift @stack;
                my $path = $relative eq "" ? "$modules/$module" : "$modules/$module/$relative";
                if (-d $path) {
                    opendir(my $sub, $path) or next;
                    push @stack, map { $relative eq "" ? $_ : "$relative/$_" } grep { !/^\./ } readdir($sub);
                    closedir($sub);
                } elsif ($relative =~ /\.pk$/) {
                    push @{$candidates{$relative}}, $module;
                }
            }
        }
        sub stub { return $_[0] =~ /^(No|Null|None)[A-Z]/ ? 1 : 0; }
        sub members {
            my ($file) = @_;
            open(my $in, "<", $file) or return 0;
            my $count = 0;
            while (my $line = <$in>) { $count++ if $line =~ /^def [A-Za-z_]/; }
            close($in);
            return $count;
        }
        for my $relative (sort keys %candidates) {
            my @list = @{$candidates{$relative}};
            next if @list < 2;
            my $best = $list[0];
            for my $module (@list[1..$#list]) {
                my ($a, $b) = (stub($best), stub($module));
                if ($a != $b) {
                    $best = $module if $a;
                } elsif (members("$modules/$module/$relative") > members("$modules/$best/$relative")) {
                    $best = $module;
                }
            }
            # PocketLang integration s1: the functions the chosen file lacks are taken from the other files of the class (in
            # list order), with their String literal lines: variant modules of one class (TempBase TsUtil has
            # intBitsToFloat, the NoneOnly one getByteArray) are all on the Java class path, and the one program needs every
            # function code of any of them calls
            open(my $in, "<", "$modules/$best/$relative") or next;
            my @lines = <$in>;
            close($in);
            my %have;
            my %literals;
            my %globals;
            my $fields = "";
            my $inDef = 0;
            for my $line (@lines) {
                $have{$1} = 1 if $line =~ /^def ([A-Za-z_][A-Za-z0-9_]*)/;
                $literals{$1} = 1 if $line =~ /^jlsc\[\"([A-Za-z0-9_]+)\"\]/;
                if ($line =~ /^# jfield (.*?)\r?$/) { $fields = $1; }
                $inDef = 1 if $line =~ /^def /;
                $globals{$1} = 1 if !$inDef && $line =~ /^([A-Za-z_][A-Za-z0-9_]*) = /;
                $inDef = 0 if $line =~ /^end\r?$/;
            }
            my $added = 0;
            my @extra;
            for my $module (@list) {
                next if $module eq $best;
                open(my $other, "<", "$modules/$module/$relative") or next;
                my @otherLines = <$other>;
                close($other);
                # newt4: only a file with the same instance fields (a function of a class with other fields reads fields the
                # chosen class has not: root GameJ2ME TouchButton cellPosition); its top level globals the chosen file has
                # not (BasicTouchButtonsBuilder SINGLETON) come with its functions
                my $otherFields = "";
                for my $line (@otherLines) { if ($line =~ /^# jfield (.*?)\r?$/) { $otherFields = $1; } }
                next if $otherFields ne $fields;
                my $copying = 0;
                my $otherInDef = 0;
                for my $line (@otherLines) {
                    if ($copying) {
                        push @extra, $line;
                        if ($line =~ /^end\r?$/) { $copying = 0; $otherInDef = 0; }
                        next;
                    }
                    $otherInDef = 1 if $line =~ /^def /;
                    $otherInDef = 0 if $line =~ /^end\r?$/;
                    if (!$otherInDef && $line =~ /^([A-Za-z_][A-Za-z0-9_]*) = / && !$globals{$1} && $line !~ /^jlsc/) {
                        $globals{$1} = 1;
                        push @extra, $line;
                        next;
                    }
                    if ($line =~ /^def ([A-Za-z_][A-Za-z0-9_]*)/ && !$have{$1}) {
                        $have{$1} = 1;
                        $added++;
                        push @extra, "# from $module\n", $line;
                        $copying = 1;
                    } elsif ($line =~ /^jlsc\[\"([A-Za-z0-9_]+)\"\]/ && !$literals{$1}) {
                        $literals{$1} = 1;
                        push @extra, $line;
                    }
                }
            }
            open(my $out, ">", "$target/$relative") or next;
            print $out @lines;
            print $out "\n" if @lines && $lines[-1] !~ /\n$/;
            print $out @extra if $added > 0;
            close($out);
            print "PocketLang duplicate file $relative: using $best (of @list)" . ($added > 0 ? ", $added more functions of the others" : "") . "\n";
        }
    ' "$dependency_dir/modules" "$tree"
fi
cp -R "$source_dir/." "$tree/"
echo "PocketLang files: $(find "$source_dir" -type f -name '*.pk' | wc -l)"

# A deep project folder plus a deep package can pass the Windows 260 character path limit, so the program is made in a
# short copy of the tree (a new folder of /tmp/pocketlang_trees, not deleted: its jprogram.pk is the program that ran)
mkdir -p /tmp/pocketlang_trees
short_tree="$(mktemp -d /tmp/pocketlang_trees/pkXXXXXX)"
cp -R "$tree/." "$short_tree/"
cd "$short_tree" || exit 1
generated="$(java "$generator" . jprogram.pk | tr -d '\r')" || { echo "$generated"; echo "PocketLang build failed: $artifact (generator)" >&2; exit 1; }
echo "$generated"
to_run=""
run_key=""
to_run_line="$(echo "$generated" | grep -E '^PocketLang static initializers to run: [0-9]+ key [0-9a-z]+$' | tail -1)"
if [[ "$to_run_line" =~ ^PocketLang\ static\ initializers\ to\ run:\ ([0-9]+)\ key\ ([0-9a-z]+)$ ]]; then
    to_run="${BASH_REMATCH[1]}"
    run_key="${BASH_REMATCH[2]}"
fi
# The classes the program has, so an optional dependency adder adds only classes no file defines
grep -h -o -E "^# j(class|interface) [A-Za-z0-9_]+" -r --include='*.pk' . | sed 's/^.* //' | sort -u > "$object_dir/defined.txt"
cp jprogram.pk "$object_dir/"
echo "PocketLang program tree: $short_tree"

errors=0
# A class no file of the program defines (an optional dependency of a dependency or a Java library class the runtime
# does not have), a member or virtual method no class of the program has, a function no file defines or called with
# another argument count, an undeclared or shadowed name, a limit, a missing literal, a duplicate function, a reserved
# name or a syntax finding: the module fails
findings="$(echo "$generated" | grep -c -E '^PocketLang (missing class|unresolved|undefined function|arity|undeclared|shadow|limit|missing literal|syntax|duplicate function|reserved|findings not shown):')"
errors=$((errors + findings))
# The run (stdin closed): the compile of the whole program, the runtime setup, the String literals and every static
# initializer. A compile error ("<file>:<line> error: ", exit 2) or a runtime error ("Error: ", exit 3) fails the run, as
# does any error line when pocket.exe exits 0 (a timeout exits 124). pocket.exe runs in the tree folder.
output="$(cd "$short_tree" && timeout "$run_seconds" "$compiler" jprogram.pk < /dev/null 2>&1 | tr -d '\r')"
status=$?
echo "$output" | head -60
if [ "$status" != "0" ] || echo "$output" | grep -q -E '^Error: |:[0-9]+ error: ' || ! echo "$output" | grep -q "^PocketLang program initialized"; then
    echo "$output" | grep -E '^Error: |:[0-9]+ error: ' | head -5
    errors=$((errors + 1))
fi
# The last two non-empty lines of the run: the run key line and the count line with the generator's N and K
last_two="$(echo "$output" | grep -v -E '^[[:space:]]*$' | tail -2)"
key_line="$(echo "$last_two" | head -1)"
count_line="$(echo "$last_two" | tail -1)"
reported="$(echo "$output" | grep -c -E '^PocketLang static initializer [A-Za-z0-9_]+ left exception ')"
if [ -z "$to_run" ] || [ -z "$run_key" ]; then
    echo "PocketLang check: the generator printed no \"PocketLang static initializers to run: N key K\" line"
    errors=$((errors + 1))
elif [ "$key_line" != "PocketLang run key: $run_key" ] || [ "$count_line" != "PocketLang static initializers run: $to_run ($reported left an exception)" ]; then
    echo "PocketLang check: the run did not end with \"PocketLang run key: <generator key>\" and \"PocketLang static initializers run: $to_run ($reported left an exception)\""
    echo "PocketLang check: last lines were: $key_line | $count_line"
    errors=$((errors + 1))
fi
if [ "$errors" = "0" ]; then
    echo "$count_line"
    echo "PocketLang checked: $artifact"
    exit 0
fi
echo "PocketLang errors: $errors (generator findings $findings, pocket.exe exit $status)"
echo "PocketLang build failed: $artifact" >&2
if [ "$fail_on_error" = "true" ]; then
    exit 1
fi
exit 0
