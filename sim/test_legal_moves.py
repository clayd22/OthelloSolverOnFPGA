import os
from pathlib import Path
import sys

import cocotb
from cocotb.triggers import Timer, RisingEdge, FallingEdge, ClockCycles, with_timeout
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


def int_array(val):
    """Convert a binary string to an integer array."""
    return [(x.integer if x.is_resolvable else 'x') for x in list(val)]

def indices_to_mask(indices, N):
    mask = np.zeros((N, N), dtype=int)
    for (i, j) in indices:
        mask[i][j] = 1
    return mask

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

    await FallingEdge(dut.clk_in)
    dut.board_in.value = np_array_to_packed(state.board, 2)
    dut.max_player_in.value = state.maximizingPlayer()

    await ClockCycles(dut.clk_in, 1)
    await RisingEdge(dut.clk_in)

    # print("board_in: ", dut.board_in.value)
    # print("board_in HDL unpacked: ")
    # print(dut.board_unpacked.value)
    # print("board_in from dut: ")
    # print(unpacked_array_to_np(dut.board_in.value, N))
    expected_legal = indices_to_mask(state.getLegalMoves(), N)
    out_legal = packed_array_to_np(dut.legal_moves_out.value, N, 1)

    print(f"expected mask: \n{expected_legal}")
    print(f"dut mask: \n{out_legal}")
    assert np.array_equal(expected_legal, out_legal)


    # print("Test passed")



@cocotb.test()
async def test_legal_moves(dut):
    """Simple testbench for legal_moves module."""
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

    s = games.OthelloStateNxN(8)
    for _ in range(50):
        s.playMove(s.getLegalMoves()[0], inplace=True)
    await test_state(dut, s)

    # await test_state(dut, games.OthelloStateNxN(6))
    # await test_state(dut, games.OthelloStateNxN(8))
    



def test_lb_runner():
    """Run the TMDS runner. Boilerplate code"""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / f for f in
        ["legal_moves.sv", "tree_arith.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'N': 8}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="legal_moves",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="legal_moves",
        test_module="test_legal_moves",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()


proj_path = Path(__file__).resolve().parent.parent
sim = os.getenv("SIM", "icarus")
sys.path.append(str(proj_path / "sim" / "model"))
sources = [proj_path / "hdl" / f for f in
    ["legal_moves.sv", "tree_arith.sv"]]
build_test_args = ["-Wall"]
parameters = {'N': 4}
sys.path.append(str(proj_path / "sim"))
runner = get_runner(sim)
runner.build(
    sources=sources,
    hdl_toplevel="legal_moves",
    always=True,
    build_args=build_test_args,
    parameters=parameters,
    timescale = ('1ns','1ps'),
    waves=True
)
run_test_args = []
