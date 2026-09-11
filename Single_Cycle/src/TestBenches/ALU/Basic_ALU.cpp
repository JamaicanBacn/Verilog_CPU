#include "VBasic_ALU.h"
#include "verilated.h"
#include "verilated_fst_c.h"
#include "include_top.h"
#include <iostream> 
#include <stdint.h>


/*

    Tests:
        Rtype
        Itype
        Ltype
        Stype
        LuiType
        JalType
        JalrType
        AUIPC

*/


int main( int argc , char** argv )
{

    VerilatedContext* context = new VerilatedContext;
    context->commandArgs(argc , argv);

    context->traceEverOn(true);

    VBasic_ALU* dut = new VBasic_ALU(context);

    VerilatedFstC* trace = new VerilatedFstC;
    dut->trace(trace , 99);
    trace->open("Waveforms/Basic_ALU.fst");

    return 0;
}


void TestRtype( VBasic_ALU* dut , VerilatedFstC* trace , VerilatedContext* context)
{
    
}

