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

project_root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
if project_root not in sys.path:
    sys.path.append(project_root)

import proof_of_concept.generate_priority_maps as pm
import proof_of_concept.games as games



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
    legal = state.getLegalMoves() 

    order_list = pm.generate_order_list(pm.get_priority_map(N), legal_mask=indices_to_mask(state.getLegalMoves(), N))
    total_order = pm.generate_order_list(pm.get_priority_map(N))
    # print('total order:\n', total_order)
    # print('order list:\n', order_list)
    # print('total order:\n', total_order)
    if len(legal) == 0:
        await FallingEdge(dut.clk_in)
        dut.moves_to_try.value = np_array_to_packed(indices_to_mask(legal, N), 1)
        await ClockCycles(dut.clk_in, 1)
        await RisingEdge(dut.clk_in)

        move_exp = (6, 6)
        move_out = (dut.move_row.value.integer, dut.move_col.value.integer)
        assert move_exp == move_out, f"found {move_out}, expected {move_exp} for no legal moves on board \n{state}"
    else:
        for i in range(len(legal)):
            print('remaining moves:\n', indices_to_mask(legal, N))
            await FallingEdge(dut.clk_in)
            dut.moves_to_try.value = np_array_to_packed(indices_to_mask(legal, N), 1)

            await ClockCycles(dut.clk_in, 1)    
            await RisingEdge(dut.clk_in)

            print(f"dut data {dut.moves_to_try.value}")
            print(f"dut ordered data {dut.try_priority_order.value}")
            print("exp index ", total_order.index(order_list[i]))
            print("idx_out ", dut.idx_out.value.integer)
            move_exp = order_list[i]
            move_out = (dut.move_row.value.integer, dut.move_col.value.integer)
            print("move exp ", move_exp)
            print("move out ", move_out)
            assert move_exp == move_out, f"found {move_out}, expected {move_exp} for move {i} on board \n{state}"

            legal.remove(move_exp)

    print("Test passed")



@cocotb.test()
async def test_move_sorter(dut):
    """Simple testbench for move_sorter module."""
    # Start clock
    clock = Clock(dut.clk_in, 10, units="ns")
    cocotb.start_soon(clock.start())

    await ClockCycles(dut.clk_in, 5)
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
        ["move_sorter.sv", "priority_encoder.sv"]]
    build_test_args = ["-Wall"]
    parameters = {'N': 8}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="move_sorter",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="move_sorter",
        test_module="test_move_sorter",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_lb_runner()


