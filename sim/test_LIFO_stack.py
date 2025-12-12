import os
from pathlib import Path
import sys

import cocotb
from cocotb.triggers import Timer, RisingEdge, FallingEdge
from cocotb.clock import Clock
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner


def int_array(val):
    """Convert a binary string to an integer array."""
    return [(x.integer if x.is_resolvable else 'x') for x in list(val)]


@cocotb.test()
async def test_lifo_stack(dut):
    """Test LIFO stack functionality."""
    print("Starting LIFO stack test.")

    # Start clock
    clock = Clock(dut.clk_in, 10, units="ns")  # 100 MHz clock
    cocotb.start_soon(clock.start())

    # Reset the DUT
    dut.rst_in.value = 1
    dut.push.value = 0
    dut.pop.value = 0
    dut.data_in.value = 0
    await RisingEdge(dut.clk_in)
    await RisingEdge(dut.clk_in)
    dut.rst_in.value = 0
    print("Reset complete.")

    print(f"STACK : ", list(dut.stack.value)[0])

    # Push data onto the stack, all with max width 10 bits
    test_data = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
    for data in test_data:
        print(f"Pushing data: {data}")
        print(f"Stack before pushing: {int_array(dut.stack.value)}")
        dut.push.value = 1
        dut.data_in.value = data
        await RisingEdge(dut.clk_in)
        dut.push.value = 0
        await RisingEdge(dut.clk_in)
        print(f"Stack after pushing: {int_array(dut.stack.value)}")

    # Verify that the stack is full if applicable
    if hasattr(dut, 'full'):
        assert dut.full.value == (len(test_data) == dut.DEPTH.value), "Stack full flag is incorrect."

    # Pop data from the stack and verify LIFO behavior
    for expected_data in reversed(test_data):
        print(f"Popping data")
        print(f"Stack before popping: {int_array(dut.stack.value)}")
        print(f"Pointer before popping: {dut.stack_ptr.value.integer}")

        await FallingEdge(dut.clk_in)
        dut.pop.value = 1
        await RisingEdge(dut.clk_in)
        actual_data = dut.data_out.value.integer
        assert dut.empty.value == 0, "Stack empty flag should be false."
        await FallingEdge(dut.clk_in)
        dut.pop.value = 0
        print(f"Stack after popping: {int_array(dut.stack.value)}")
        print(f"Pointer after popping: {dut.stack_ptr.value.integer}")
        assert actual_data == expected_data, f"Expected {expected_data}, got {actual_data}"

    print("LIFO stack test completed successfully.")


def test_lb_runner():
    """Run the TMDS runner. Boilerplate code"""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / f for f in
        ["LIFO_stack.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'WIDTH': 10, 'DEPTH': 10}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="LIFO_stack",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="LIFO_stack",
        test_module="test_LIFO_stack",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()