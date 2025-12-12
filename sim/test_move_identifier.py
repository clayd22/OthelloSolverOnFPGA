# sanity check for the divider module, should take 16 cycles

import cocotb
import os
import random
import sys
from math import log
import logging
from pathlib import Path
from cocotb.clock import Clock
from cocotb.triggers import Timer, ClockCycles, RisingEdge, FallingEdge, ReadOnly,with_timeout
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner

TEST_ITER = 100

async def reset(rst,clk):
    """ Helper function to issue a reset signal to our module """
    rst.value = 1
    await ClockCycles(clk,3)
    rst.value = 0
    await ClockCycles(clk,2)

@cocotb.test()
async def test_main(dut):
    random.seed(1337)
    cocotb.start_soon(Clock(dut.clk_in, 10, units="ns").start())
    await reset(dut.rst_in, dut.clk_in)
    async def test(primer):
        x_min, x_max, y_min, y_max, x_coord, y_coord = await primer()
        expected_x = ((x_coord - x_min) * 8) // (x_max - x_min)
        expected_y = ((y_coord - y_min) * 8) // (y_max - y_min)
        counter = 0
        while counter < 40:
            await RisingEdge(dut.clk_in)
            await ReadOnly()
            if dut.valid_out.value == 1:
                assert dut.x_out.value == expected_x, f"expected {expected_x}, got {dut.x_out.value.integer}"
                assert dut.y_out.value == expected_y, f"expected {expected_y}, got {dut.y_out.value.integer}"
                break
            counter += 1
        if counter == 40:
            assert False, f"took too many cycles"
        await FallingEdge(dut.clk_in)
        dut._log.info(f"passed test, got ({dut.x_out.value.integer}, {dut.y_out.value.integer})")
    async def first():
        await ClockCycles(dut.clk_in, 3)
        x_min = 0
        x_max = 100
        y_min = 0
        y_max = 500
        x_coord = 20
        y_coord = 63
        await FallingEdge(dut.clk_in)
        dut.min_x_in.value = x_min
        dut.min_y_in.value = y_min
        dut.max_x_in.value = x_max
        dut.max_y_in.value = y_max
        dut.valid_board_in.value = True
        await ClockCycles(dut.clk_in, 1)
        dut.valid_board_in.value = False
        await ClockCycles(dut.clk_in, 3)
        dut.x_in.value = x_coord
        dut.y_in.value = y_coord
        dut.valid_piece_in.value = True
        await ClockCycles(dut.clk_in, 1)
        dut.valid_piece_in.value = False
        await ClockCycles(dut.clk_in, 3)
        return (x_min, x_max, y_min, y_max, x_coord, y_coord)

    async def second():
        await ClockCycles(dut.clk_in, 3)
        x_min = 10
        x_max = 200
        y_min = 50
        y_max = 250
        x_coord = 111
        y_coord = 90
        await FallingEdge(dut.clk_in)
        dut.x_in.value = x_coord
        dut.y_in.value = y_coord
        dut.valid_piece_in.value = True
        await ClockCycles(dut.clk_in, 1)
        dut.valid_piece_in.value = False
        await ClockCycles(dut.clk_in, 3)
        dut.min_x_in.value = x_min
        dut.min_y_in.value = y_min
        dut.max_x_in.value = x_max
        dut.max_y_in.value = y_max
        dut.valid_board_in.value = True
        await ClockCycles(dut.clk_in, 1)
        dut.valid_board_in.value = False
        await ClockCycles(dut.clk_in, 3)
        return (x_min, x_max, y_min, y_max, x_coord, y_coord)

    async def third():
        await ClockCycles(dut.clk_in, 3)
        x_min = 20
        x_max = 100
        y_min = 30
        y_max = 300
        x_coord = 90
        y_coord = 111
        await FallingEdge(dut.clk_in)
        dut.x_in.value = x_coord
        dut.y_in.value = y_coord
        dut.valid_piece_in.value = True
        dut.min_x_in.value = x_min
        dut.min_y_in.value = y_min
        dut.max_x_in.value = x_max
        dut.max_y_in.value = y_max
        dut.valid_board_in.value = True
        await ClockCycles(dut.clk_in, 1)
        dut.valid_board_in.value = False
        dut.valid_piece_in.value = False
        await ClockCycles(dut.clk_in, 3)
        return (x_min, x_max, y_min, y_max, x_coord, y_coord)

    await test(first)
    await test(second)
    await test(third)

def division_runner():
    """Simulate the counter using the Python runner."""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / "divider.sv", proj_path / "hdl" / "move_identifier.sv"]
    parameters = {}
    build_test_args = ["-Wall"]
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="move_identifier",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="move_identifier",
        test_module="test_move_identifier",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    division_runner()