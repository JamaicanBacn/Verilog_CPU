#!/usr/bin/env sh
set -eu
cd "$(dirname "$0")"

if [ "$#" -eq 0 ]; then set -- test; fi
case "$1" in
    all|test) shift; set -- test "$@" ;;
    programcounter) shift; set -- ProgramCounter "$@" ;;
    regfile) shift; set -- RegFile "$@" ;;
    basic_alu) shift; set -- Basic_ALU "$@" ;;
    multiplication) shift; set -- MultiplicationUnit "$@" ;;
    division) shift; set -- DivisionUnit "$@" ;;
    forward) shift; set -- ForwardingUnit "$@" ;;
    immgen) shift; set -- ImmGen "$@" ;;
esac

exec make "$@"
