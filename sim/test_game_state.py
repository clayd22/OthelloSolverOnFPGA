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

'''
input wire clk_in,
input wire rst_in,
input wire data_valid_in,
input wire [$clog2(N)-1:0] move_row_in,
input wire [$clog2(N)-1:0] move_col_in,
output logic [0:2*N*N-1] board_out,
// if legal_moves_out == 0, wait a cycle for the turn to be skipped
output logic [0:N*N-1] legal_moves_out,
// 0 for black, 1 for white
output logic next_player_out,
output logic error_out
'''

# Get the absolute path of the parent directory
project_root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))

# Add the parent directory to sys.path
if project_root not in sys.path:
    sys.path.append(project_root)

import proof_of_concept.games as games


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
    
    print(f"Testing state:")
    print(state)

    await FallingEdge(dut.clk_in)
    assert np.array_equal(state.board, packed_array_to_np(dut.board_out.value, N, 2)), f"Board output: expected {state.board}, got {packed_array_to_np(dut.board_out.value, N, 2)}"
    assert (1 if state.maximizingPlayer() else 0) == dut.next_player_out.value, f"Next player signal: expected {1 if state.maximizingPlayer() else 0}, got {dut.next_player_out.value}"
    assert dut.error_out.value != 1, "Error signal raised"
    print("TEST PASSED")

async def make_move(dut, move):
    await FallingEdge(dut.clk_in)
    dut.data_valid_in.value = 1
    dut.move_row_in.value = move[0]
    dut.move_col_in.value = move[1]

    await RisingEdge(dut.clk_in)
    await FallingEdge(dut.clk_in)
    dut.data_valid_in.value = 0


@cocotb.test()
async def test_game_state(dut):
    """Simple testbench for game_state module."""
    # Start clock
    clock = Clock(dut.clk_in, 10, units="ns")
    cocotb.start_soon(clock.start())

    dut.data_valid_in.value = 0
    dut.rst_in.value = 1
    await RisingEdge(dut.clk_in)
    await RisingEdge(dut.clk_in)
    dut.rst_in.value = 0
    await ClockCycles(dut.clk_in, 5)

    s = games.OthelloState()
    await test_state(dut, s)
    for i in range(60):
        legal_moves = s.getLegalMoves()
        print(s)
        print(s.getLegalMoves())
        if len(legal_moves) == 0:
            print("No legal moves")
            return
        move = random.choice(legal_moves)
        s.playMove(move, inplace=True)
        await make_move(dut, move)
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
        ["game_state.sv", "legal_moves.sv", "flipper.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'N': 8, 'LEGAL_MOVES':32}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="game_state",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="game_state",
        test_module="test_game_state",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()


