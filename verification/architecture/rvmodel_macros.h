#ifndef _RVMODEL_MACROS_H
#define _RVMODEL_MACROS_H
#define RVMODEL_DATA_SECTION
#define STANDARD_SM_SUPPORTED
#define RVMODEL_BOOT_TO_MMODE \
  rvtest_boot_to_mmode: ;\
  csrw mie, zero ;\
  RVTEST_TRAP_PROLOG M ;\
  rvtest_boot_to_mmode_csr_init: ;\
  LI(t0, MSTATUS_MPP) ;\
  csrw mstatus, t0

// Unmapped on the MD32 bus and outside Sail RAM.
#define RVMODEL_ACCESS_FAULT_ADDRESS 0x40000000
// Runner.cpp watches for a completed word store, including a store of zero.
#define MD32_EXIT(status) \
  li t0, 0x007ffffc ;\
  li t1, status ;\
  sw t1, 0(t0) ;\
  j .
#define RVMODEL_HALT_PASS MD32_EXIT(0)
#define RVMODEL_HALT_FAIL MD32_EXIT(1)
#define RVMODEL_IO_WRITE_STR(_R1, _R2, _R3, _STR_PTR)
#define RVMODEL_INTERRUPT_LATENCY 100
#define RVMODEL_TIMER_INT_SOON_DELAY 100
#endif
