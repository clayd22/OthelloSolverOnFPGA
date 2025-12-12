import os
from pathlib import Path
import sys

import cocotb
from cocotb.triggers import Timer, RisingEdge, FallingEdge, ClockCycles
from cocotb.clock import Clock
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner
import numpy as np
import random

# Get the absolute path of the parent directory
project_root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))

# Add the parent directory to sys.path
if project_root not in sys.path:
    sys.path.append(project_root)

import proof_of_concept.games as games
import proof_of_concept.solvers as solvers

def packed_array_to_np(arr, N, element_width):
    '''
    take in a binary packed array as an integer. split it up into element_width bit chunks, reorder them so the they read left to right, top to bottom
    then convert to a numpy array
    '''
    binary_string = f'{arr.integer:0{element_width}b}'
    # pad with 0 on left to make sure it is N*N*element_width bits long
    binary_string = '0'*(N*N*element_width - len(binary_string)) + binary_string
    arr1d = [int(binary_string[i:i+element_width], 2) for i in range(0, len(binary_string), element_width)]
    return np.array(arr1d).reshape((N, N))

def np_array_to_packed(arr, element_width):
    arr1d = [int(i) for row in arr for i in row]
    binary_string = ''
    for i in arr1d:
        binary_string += f'{i:0{element_width}b}'
    return int(binary_string, 2)


async def test_state(dut, state):
    N = state.N
    print(f"Testing board:")
    print(state)
    # Reset DUT
    legal = state.getLegalMoves() 

    for (i, j) in legal:
        await FallingEdge(dut.clk_in)
        dut.board_in.value = np_array_to_packed(state.board, 2)
        dut.max_player_in.value = state.maximizingPlayer()
        dut.move_in_row.value = i
        dut.move_in_col.value = j

        await RisingEdge(dut.clk_in)
        state_exp = state.playMove((i, j), inplace=False)

        board_out = packed_array_to_np(dut.board_out.value, N=N, element_width=2)
        assert np.array_equal(board_out, state_exp.board), f"found {board_out}, expected {state_exp.board} for move {i, j} on board \n{state}"


    print("Test passed")



@cocotb.test()
async def test_flipper(dut):
    """Simple testbench for flipper module."""
    # Start clock
    clock = Clock(dut.clk_in, 10, units="ns")
    cocotb.start_soon(clock.start())

    dut.rst_in.value = 1
    await RisingEdge(dut.clk_in)
    await RisingEdge(dut.clk_in)
    dut.rst_in.value = 0

    s = games.OthelloStateNxN(8)
    for _ in range(64):
        await test_state(dut, s)
        if len(s.getLegalMoves()) == 0:
            break
        s.playMove(random.choice(s.getLegalMoves()), inplace=True)

    # await test_state(dut, games.OthelloStateNxN(6))
    # await test_state(dut, games.OthelloStateNxN(8))
    



def test_lb_runner():
    """Run the TMDS runner. Boilerplate code"""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / f for f in
        ["flipper.sv", "tree_arith.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'N': 8}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="flipper",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="flipper",
        test_module="test_flipper",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()


proj_path = Path(__file__).resolve().parent.parent
sim = os.getenv("SIM", "icarus")
sys.path.append(str(proj_path / "sim" / "model"))
sources = [proj_path / "hdl" / f for f in
    ["flipper.sv", "tree_arith.sv"]]
build_test_args = ["-Wall"]
parameters = {'N': 8}
sys.path.append(str(proj_path / "sim"))
runner = get_runner(sim)
runner.build(
    sources=sources,
    hdl_toplevel="flipper",
    always=True,
    build_args=build_test_args,
    parameters=parameters,
    timescale = ('1ns','1ps'),
    waves=True
)
run_test_args = []
