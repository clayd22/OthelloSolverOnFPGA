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
parameter N = 8, // board width
parameter MAX_SEARCH_DEPTH=10)( 
input wire clk_in,
input wire rst_in,
input wire data_valid_in,
input wire [1:0] board_in [0:N-1][0:N-1], // unpacked array: 0 for no piece, 1 for black, 2 for white
input wire max_player_in,
input wire [$clog2(MAX_SEARCH_DEPTH)-1:0] search_depth_in,
output logic [$clog2(N)-1:0] move_out [0:1],
output logic signed [$clog2(MAX_VALUE)-1:0] eval_out, 
output logic data_valid_out
'''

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

async def test_search(dut, state, depth, sorting=False):
    N = state.N
    
    print(f"Testing board:")
    print(state)
    best_move, eval, visits, cycles = solvers.alpha_beta_stack(state, depth, sorting=sorting, verbose_level=1)

    await FallingEdge(dut.clk_in)
    # print(state.maximizingPlayer())
    if state.maximizingPlayer():
        dut.max_player_in.value = 1
        # print("max player is 1")
    else:
        dut.max_player_in.value = 0
        # print("max player is 0")
    dut.board_in.value = np_array_to_packed(state.board, 2)
    dut.search_depth_in.value = depth

    dut.data_valid_in.value = 1
    await RisingEdge(dut.clk_in)
    dut.data_valid_in.value = 0
    # packed_inp = bin(np_array_to_packed(state.board, 2))[2:]
    # # split every 4 bits with a space
    # packed_inp = '0' * (N*N*2 - len(packed_inp)) + packed_inp
    # packed_inp = ' '.join([packed_inp[i:i+4] for i in range(0, len(packed_inp), 4)])
    # print("dut board input:\n", packed_inp)
    # print("EXPECTED MAX PLAYER", 1 if state.maximizingPlayer() else 0)


    await RisingEdge(dut.clk_in)
    # print("max player: ", dut.max_player_in.value)
    # print("dut board:\n", packed_array_to_np(dut.pop_board.value, N, 2))
    # print("dut legal moves:\n", packed_array_to_np(dut.legal_moves.value, N, 1))

    # await RisingEdge(dut.clk_in)

    await with_timeout(RisingEdge(dut.data_valid_out), 10, 'us') # allow some time for solve
    await ClockCycles(dut.clk_in, 1)
    best_move_out = (dut.move_out_row.value.integer, dut.move_out_col.value.integer)
    eval_out = dut.eval_out.value.signed_integer
    num_visited_out = dut.num_visited.value.integer
    cycles_out= dut.cycles.value.integer

    if best_move is None:
        best_move = (6, 6)

    # print(f"expected move: {best_move}, found move: {best_move_out}")
    print(f"expected eval: {eval}, found eval: {eval_out}")
    # print(f"num visited: {num_visited}")

    assert best_move == best_move_out, f"found {best_move_out}, expected {best_move} for depth {depth} on board \n{state}"
    assert eval == eval_out, f"found {eval_out}, expected {eval} for depth {depth} on board \n{state}"
    assert visits == num_visited_out, f"found {num_visited_out}, expected {visits} for depth {depth} on board \n{state}"
    # assert cycles == cycles_out, f"found {cycles_out}, expected {cycles} for depth {depth} on board \n{state}"

    print("TEST PASSED")



@cocotb.test()
async def test_solver(dut):
    """Simple testbench for solver module."""
    # Start clock
    clock = Clock(dut.clk_in, 10, units="ns")
    cocotb.start_soon(clock.start())

    dut.data_valid_in.value = 0
    dut.rst_in.value = 1
    await RisingEdge(dut.clk_in)
    await RisingEdge(dut.clk_in)
    dut.rst_in.value = 0
    await ClockCycles(dut.clk_in, 5)

    for depth in range(1, 4):
        s = games.OthelloStateNxN(8)
        for _ in range(5):
            await test_search(dut, s, depth, sorting=True)
            if s.gameOver():
                break
            s.playMove(random.choice(s.getLegalMoves()), inplace=True)
        for _ in range(52):
            if s.gameOver():
                break
            s.playMove(random.choice(s.getLegalMoves()), inplace=True)
        for _ in range(5):
            await test_search(dut, s, depth, sorting=True)
            if s.gameOver():
                break
            s.playMove(random.choice(s.getLegalMoves()), inplace=True)
        print(f"\n\n----PASSED ALL TESTS FOR DEPTH {depth}----")
    

    # await test_state(dut, games.OthelloStateNxN(6))
    # await test_state(dut, games.OthelloStateNxN(8))
    



def test_lb_runner():
    """Run the TMDS runner. Boilerplate code"""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / f for f in
        ["solver.sv", "legal_moves.sv", "flipper.sv", "move_sorter.sv", "priority_encoder.sv", "tree_arith.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'N': 8}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="solver",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="solver",
        test_module="test_solver",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()


