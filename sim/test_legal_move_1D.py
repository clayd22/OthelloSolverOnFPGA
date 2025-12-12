import os
from pathlib import Path
import sys

import cocotb
from cocotb.triggers import Timer, RisingEdge, FallingEdge, ClockCycles
from cocotb.clock import Clock
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner
import numpy as np

# Get the absolute path of the parent directory
project_root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))

# Add the parent directory to sys.path
if project_root not in sys.path:
    sys.path.append(project_root)

import proof_of_concept.games as games
import proof_of_concept.solvers as solvers


def int_array(val):
    """Convert a binary string to an integer array."""
    return [(x.integer if x.is_resolvable else 'x') for x in list(val)]

def line_to_packed_array(line, element_width=2):
    """Convert a np N-long array to a packed binary string."""
    packed_list = [int(x) for x in line]
    packed_bin = 0
    for i, x in enumerate(reversed(packed_list)):
        packed_bin = x << element_width*i | packed_bin
    return packed_bin


async def test_line(dut, line, max_player, expect):
    print(f"Testing line: ")
    print(line)
    print('max_player: ')
    print(max_player)
    # Reset DUT
    dut.rst_in.value = 1
    await RisingEdge(dut.clk_in)
    await RisingEdge(dut.clk_in)
    dut.rst_in.value = 0
 

    await FallingEdge(dut.clk_in)
    dut.line_in.value = line
    dut.max_player_in.value = max_player

    await RisingEdge(dut.clk_in)
    await ClockCycles(dut.clk_in, 10)
    await RisingEdge(dut.clk_in)

    print(f"Line in: {dut.line_in.value}")
    print(f"player color: {dut.player_color.value}")
    print(f"opp color: {dut.opp_color.value}")
    out_legal = dut.legal_out.value
    print(f"got: \n{out_legal}")
    assert expect == out_legal, f"Expected {expect}, got {out_legal}"
    # print("Test passed")



@cocotb.test()
async def test_legal_move_1D(dut):
    """Simple testbench for legal_move_1D module."""
    # Start clock
    clock = Clock(dut.clk_in, 10, units="ns")
    cocotb.start_soon(clock.start())

    await test_line(dut, [0 for _ in range(8)], 1, 0)
    await test_line(dut, [0 for _ in range(8)], 0, 0)
    await test_line(dut, [0, 1, 2, 2, 2, 2, 0, 0], 1, 0)
    await test_line(dut, [0, 1, 2, 2, 2, 2, 0, 0], 0, 1)
    await test_line(dut, [0, 2, 2, 2, 2, 2, 1, 0], 1, 1)
    # await test_move(dut, games.OthelloState(), (3, 2))
    # await test_move(dut, games.OthelloState(), (4, 2))
    



def test_lb_runner():
    """Run the TMDS runner. Boilerplate code"""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / f for f in
        ["legal_move_1D.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'length': 8}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="legal_move_1D",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="legal_move_1D",
        test_module="test_legal_move_1D",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()


proj_path = Path(__file__).resolve().parent.parent
sim = os.getenv("SIM", "icarus")
sys.path.append(str(proj_path / "sim" / "model"))
sources = [proj_path / "hdl" / f for f in
    ["legal_move_1D.sv"]]
build_test_args = ["-Wall"]
parameters = {'length': 8}
sys.path.append(str(proj_path / "sim"))
runner = get_runner(sim)
runner.build(
    sources=sources,
    hdl_toplevel="legal_move_1D",
    always=True,
    build_args=build_test_args,
    parameters=parameters,
    timescale = ('1ns','1ps'),
    waves=True
)
run_test_args = []
