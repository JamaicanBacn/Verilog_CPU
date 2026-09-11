#include <stdio.h> // for stderr
#include <stdlib.h> // for exit()
#include "types.h"
#include "utils.h"
#include "riscv.h"

void execute_rtype(Instruction, Processor *);
void execute_itype_except_load(Instruction, Processor *);
void execute_branch(Instruction, Processor *);
void execute_jal(Instruction, Processor *);
void execute_load(Instruction, Processor *, Byte *);
void execute_store(Instruction, Processor *, Byte *);
void execute_ecall(Processor *, Byte *);
void execute_lui(Instruction, Processor *);

void execute_instruction(uint32_t instruction_bits, Processor *processor,Byte *memory) {    
    Instruction instruction = parse_instruction(instruction_bits);
    switch(instruction.opcode) {
        case 0x33:
            execute_rtype(instruction, processor);
            break;
        case 0x13:
            execute_itype_except_load(instruction, processor);
            break;
        case 0x73:
            execute_ecall(processor, memory);
            break;
        case 0x63:
            execute_branch(instruction, processor);
            break;
        case 0x6F:
            execute_jal(instruction, processor);
            break;
        case 0x23:
            execute_store(instruction, processor, memory);
            break;
        case 0x03:
            execute_load(instruction, processor, memory);
            break;
        case 0x37:
            execute_lui(instruction, processor);
            break;
        default: // undefined opcode
            handle_invalid_instruction(instruction);
            exit(-1);
            break;
    }
}

void execute_rtype(Instruction instruction, Processor *processor) {
    
    
    //shortcuts cause im lazy
    unsigned int rd = instruction.rtype.rd;
    unsigned int rs1 = instruction.rtype.rs1;
    unsigned int rs2 = instruction.rtype.rs2;
    Register *R = processor->R; 
    sDouble result;

    switch (instruction.rtype.funct3){
        case 0x0:
            switch (instruction.rtype.funct7) {
                case 0x0:
                    // Add
                    processor->R[instruction.rtype.rd] =
                        ((sWord)processor->R[instruction.rtype.rs1]) +
                        ((sWord)processor->R[instruction.rtype.rs2]);
                    break;
                case 0x1:
                    // Mul
                    processor->R[instruction.rtype.rd] =
                        ((sWord)processor->R[instruction.rtype.rs1]) *
                        ((sWord)processor->R[instruction.rtype.rs2]);
                    break;
                case 0x20:
                    // Sub
                    processor->R[instruction.rtype.rd] =
                        ((sWord)processor->R[instruction.rtype.rs1]) -
                        ((sWord)processor->R[instruction.rtype.rs2]);
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                    break;
            }
            break;

        /* YOUR CODE HERE */
	    /* deal with other cases */
        case 0x01:
            switch( instruction.rtype.funct7){
                case 0x00:
                    // SLL
                    R[rd] = R[rs1] << (R[rs2]&0x1F);
                    break;
                case 0x01:
                    // MULH
                    result = ((sWord)R[rs1])*((sWord)R[rs2]);
                    R[rd] = (Word)(result >> 32);
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                break;
            }
            break;

        case 0x2:
            switch (instruction.rtype.funct7){
                case 0x00:
                    // SLT
                    R[rd] = ((sWord)R[rs1] < (sWord)R[rs2]) ? 1:0;
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                    break;
            }
            break;

        case 0x04:
            switch( instruction.rtype.funct7){
                case 0x00:
                    // XOR
                    R[rd] = R[rs1]^ R[rs2];
                    break;
                case 0x01:
                    // DIV
                    R[rd] = ((sWord)R[rs1])/((sWord)R[rs2]);
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                break;
            }
            break;
        case 0x5:
            switch (instruction.rtype.funct7){
                case 0x00:
                    // SRL
                    R[rd] = R[rs1] >> (R[rs2]&0x1F);
                    break;
                case 0x20:
                    // SRA
                    R[rd] = (sWord)R[rs1] >> (R[rs2]&0x1F);
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                break;
            }
            break;

        case 0x6:
            switch (instruction.rtype.funct7){
                case 0x00:
                    // OR
                    R[rd] = R[rs1] | R[rs2];
                    break;
                case 0x01:
                    // REM
                    R[rd] = (sWord)R[rs1] % (sWord)R[rs2];
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                break;
            }
            break;

        case 0x7:
            switch (instruction.rtype.funct7) {
                case 0x00:
                    // and
                    R[rd] = R[rs1] & R[rs2];
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                break;

            }
            break;
        default:
            handle_invalid_instruction(instruction);
            exit(-1);
            break;
    }
    // update PC
    processor->PC += 4;

}

void execute_itype_except_load(Instruction instruction, Processor *processor) {

    unsigned int imm_5_to_11 = (Word)(instruction.itype.imm & 0xFE0) >> 5;
    unsigned int imm_0_to_4  = instruction.itype.imm & 0x01F;
    int signedImm = sign_extend_number(instruction.itype.imm, 12);

    unsigned int rd  = instruction.rtype.rd;
    unsigned int rs1 = instruction.rtype.rs1;   

    switch (instruction.itype.funct3) {
    /* YOUR CODE HERE */
    /* call print_itype_except_load */
        case 0x0:
            // ADDI
            processor->R[rd] = ((sWord)processor->R[rs1]) + signedImm;
            break;

        case 0x1:
            switch (imm_5_to_11) {
                case 0x00:
                    // SLLI
                    processor->R[rd] = ((Word)processor->R[rs1]) << (imm_0_to_4);
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                break;
            }
            break;

        case 0x2:
            // SLTI
            processor->R[rd] = (sWord)processor->R[rs1] < (signedImm);
            break;

        case 0x4:
            // XORI
            processor->R[rd] = processor->R[rs1] ^ signedImm;
            break;

        case 0x5:
            switch (imm_5_to_11){
                case 0x00:
                    // SRLI
                    processor->R[rd] = ((Word)processor->R[rs1]) >> (imm_0_to_4);
                    break;
                case 0x20:
                    // SRAI
                    processor->R[rd] = ((sWord)processor->R[rs1]) >> (imm_0_to_4);
                    break;
                default:
                    handle_invalid_instruction(instruction);
                    exit(-1);
                break;
            }
            break;

        case 0x6:
            // ORI
            processor->R[rd] = processor->R[rs1] | signedImm;
            break;

        case 0x7:
            //ANDI
            processor->R[rd] = processor->R[rs1] & signedImm;
            break;

        default:
            handle_invalid_instruction(instruction);
            exit(-1);
            break;  
    }

    processor->PC += 4;


}

void execute_ecall(Processor *p, Byte *memory) {
    Register i;
    
    // syscall number is given by a0 (x10)
    // argument is given by a1
    switch(p->R[10]) {
        case 1: // print an integer
            printf("%d",p->R[11]);
            p->PC += 4;
            break;
        case 4: // print a string
            for(i=p->R[11];i<MEMORY_SPACE && load(memory,i,LENGTH_BYTE);i++) {
                printf("%c",load(memory,i,LENGTH_BYTE));
            }
            p->PC += 4;
            break;
        case 10: // exit
            printf("exiting the simulator\n");
            exit(0);
            break;
        case 11: // print a character
            printf("%c",p->R[11]);
            p->PC += 4;
            break;
        default: // undefined ecall
            printf("Illegal ecall number %d\n", p->R[10]);
            exit(-1);
            break;
    }
}

void execute_branch(Instruction instruction, Processor *processor) {

    //shortcuts cause im lazy
    unsigned int rs1 = instruction.sbtype.rs1;
    unsigned int rs2 = instruction.sbtype.rs2;
    int offset = get_branch_offset(instruction);
    Register *R = processor->R;

    switch (instruction.sbtype.funct3) {
        /* YOUR CODE HERE */
        case 0x0:
            //beq
            if(R[rs1] == R[rs2])
                processor->PC += offset;
            else
                processor->PC += 4;
            break;
        case 0x1:
            //bne
            if(R[rs1] != R[rs2])
                processor->PC += offset;
            else
                processor->PC += 4;
            break;
        default:
            handle_invalid_instruction(instruction);
            exit(-1);
            break;
    }

}

void execute_load(Instruction instruction, Processor *processor, Byte *memory) {
        
    unsigned int rs1 = instruction.itype.rs1;
    unsigned int rd  = instruction.itype.rd;
    int imm = sign_extend_number(instruction.itype.imm , 12);

    Address address = processor->R[rs1] + imm;
    unsigned int loaded_value = 0;

    switch (instruction.itype.funct3) {
      /* YOUR CODE HERE */
      /* call print_load */
        case 0x0:
            //LB
            loaded_value = load(memory , address , LENGTH_BYTE );
            processor->R[rd] = sign_extend_number(loaded_value , 8 * LENGTH_BYTE);
            break;
        case 0x1:
            //LH
            loaded_value = load(memory , address , LENGTH_HALF_WORD );
            processor->R[rd] = sign_extend_number(loaded_value , 8 * LENGTH_HALF_WORD);
            break;
        case 0x2:
            //LW
            loaded_value = load(memory , address , LENGTH_WORD );
            processor->R[rd] = loaded_value;
            break;

        default:
            handle_invalid_instruction(instruction);
            exit(-1);
            break;
    } 

    processor->PC += 4;

}

void execute_store(Instruction instruction, Processor *processor, Byte *memory) {
    
    unsigned int rs1 = instruction.stype.rs1;
    unsigned int rs2 = instruction.stype.rs2;
    
    int offset = get_store_offset(instruction);

    Address address = processor->R[rs1] + offset;


    switch (instruction.stype.funct3) {
      /* YOUR CODE HERE */
      /* call print_store */
        
        case 0x00:
            //SB
            store( memory , address , LENGTH_BYTE, processor->R[rs2] );
            break;

        case 0x01:
            //SH
            store( memory , address , LENGTH_HALF_WORD, processor->R[rs2] );
            break;

        case 0x02:
            //SW
            store( memory , address , LENGTH_WORD, processor->R[rs2]);
            break;
        
        default:
            handle_invalid_instruction(instruction);
            exit(-1);
            break;
    }

    processor->PC += 4;


}

void execute_jal(Instruction instruction, Processor *processor) {
    /* YOUR CODE HERE */
    
    //shortcuts cause im lazy
    unsigned int rd = instruction.ujtype.rd;
    Register *R = processor->R; 
    int offset = get_jump_offset(instruction);

    R[rd] = processor->PC + 4;
    processor->PC += offset;

}

void execute_lui(Instruction instruction, Processor *processor) {
    /* YOUR CODE HERE */

    unsigned int rd = instruction.utype.rd;
    unsigned int imm = instruction.utype.imm << 12;
    processor->R[rd] = imm;

    processor->PC += 4;

}

void store(Byte *memory, Address address, Alignment alignment, Word value) {
    /* YOUR CODE HERE */
    //check the type of the data requested

    if(alignment == LENGTH_BYTE)
    {
        memory[address] = value;
    
    }
    else if(alignment == LENGTH_HALF_WORD)
    {
        memory[address+1] = value >> 8;
        memory[address]   = value;
    }
    else if(alignment == LENGTH_WORD)
    {
        memory[address + 3] = value >> 24;
        memory[address + 2] = value >> 16;
        memory[address + 1] = value >> 8 ;
        memory[address]     = value;
    }
    else {
        printf("Error: Unrecognized alignment %d\n", alignment);
        exit(-1);
    }

}

Word load(Byte *memory, Address address, Alignment alignment) {
    if(alignment == LENGTH_BYTE) {
        return memory[address];
    } else if(alignment == LENGTH_HALF_WORD) {
        return (memory[address+1] << 8) + memory[address];
    } else if(alignment == LENGTH_WORD) {
        return (memory[address+3] << 24) + (memory[address+2] << 16)
               + (memory[address+1] << 8) + memory[address];
    } else {
        printf("Error: Unrecognized alignment %d\n", alignment);
        exit(-1);
    }
}
