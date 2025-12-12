import os
from pathlib import Path
import sys

import cocotb
from cocotb.triggers import Timer, RisingEdge, FallingEdge, ClockCycles, ReadOnly
from cocotb.clock import Clock
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner
import numpy as np
import random

project_root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
if project_root not in sys.path:
    sys.path.append(project_root)

import proof_of_concept.generate_priority_maps as pm
import proof_of_concept.games as games




async def test_value(dut, value):
    print(f"Testing value: {bin(value).zfill(64)}")

    # Calculate expected index (position of the most significant '1' bit)
    expected = len(bin(value)) - bin(value).rfind('1') - 1

    dut.data.value = value

    await ReadOnly()
    index_out = dut.index.value

    assert index_out == expected, f"Expected {expected}, got {index_out}"

    print("Test passed")
    await Timer(1, units="ns")  # Ensure we return to a write-allowed phase



@cocotb.test()
async def test_priority_encoder(dut):
    """Simple testbench for priority_encoder module."""
    # Start clock
    # clock = Clock(dut.clk_in, 10, units="ns")
    # cocotb.start_soon(clock.start())

    await test_value(dut, 0b11111000011)
    await test_value(dut, 0b1)
    await test_value(dut, 0b10)
    await test_value(dut, 0b1000)
    await test_value(dut, 0b100000000)

    



def test_lb_runner():
    """Run the TMDS runner. Boilerplate code"""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / f for f in
        ["priority_encoder.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'width': 64}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="priority_encoder",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="priority_encoder",
        test_module="test_priority_encoder",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()


