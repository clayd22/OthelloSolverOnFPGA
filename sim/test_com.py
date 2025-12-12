import cocotb
from cocotb.triggers import Timer
import os
from pathlib import Path
import sys

from cocotb.clock import Clock
from cocotb.triggers import Timer, ClockCycles, RisingEdge, FallingEdge, ReadOnly,ReadWrite,with_timeout, First, Join
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner

from random import getrandbits

async def reset(rst,clk):
    """ Helper function to issue a reset signal to our module """
    rst.value = 1
    await ClockCycles(clk,3)
    rst.value = 0
    await ClockCycles(clk,2)

async def test_frame(dut, filter, x_range=120, y_range=72):
    x_valid_sum = 0
    y_valid_sum = 0
    valid_cnt = 0
    for x in range(x_range):
        for y in range(y_range):
            # print(x, y)
            dut.x_in.value = x
            dut.y_in.value = y
            if filter(x,y):
                dut.valid_in.value = 1
                x_valid_sum += x
                y_valid_sum += y
                valid_cnt += 1
            else:
                dut.valid_in.value = 0
            await ReadOnly()
            assert dut.valid_out.value == 0
            await ClockCycles(dut.clk_in, 1)
    dut.valid_in.value = 0
    dut.tabulate_in.value = 1
    if valid_cnt != 0:
        counter = 0
        while dut.valid_out.value == 0:
            assert counter < 10000
            counter += 1
            await ClockCycles(dut.clk_in, 1)
            dut.tabulate_in.value = 0
        await ReadOnly()
        expected_x = x_valid_sum // valid_cnt
        expected_y = y_valid_sum // valid_cnt
        dut._log.info(f"Hit valid out, expecting ({expected_x}, {expected_y})")
        dut._log.info(f"Got ({dut.x_out.value.integer}, {dut.y_out.value.integer})")
        assert dut.x_out.value == expected_x and dut.y_out.value == expected_y
    else:
        for i in range(100):
            await ClockCycles(dut.clk_in, 1)
            dut.tabulate_in.value = 0
            await ReadOnly()
            assert dut.valid_out.value == 0
        dut._log.info("passed case with 0 valid pixels")
    await ClockCycles(dut.clk_in, 1)


@cocotb.test()
async def test_com(dut):
    cocotb.start_soon(Clock(dut.clk_in, 10, units="ns").start())
    await reset(dut.rst_in, dut.clk_in)
    dut.x_in.value = 0
    dut.y_in.value = 0
    dut.valid_in.value = 0
    dut.tabulate_in.value = 0
    await test_frame(dut, lambda x, y: x == y and x < 70)
    await test_frame(dut, lambda x, y: x < 70 and y == 10)
    await test_frame(dut, lambda x, y: x == 13 and y == 37)
    await test_frame(dut, lambda x, y: True)
    await test_frame(dut, lambda x, y: False)
    await test_frame(dut, lambda x, y: x + y == 50)
    await test_frame(dut, lambda x, y: 2*x**2 - y == 13)
    # await test_frame(dut, lambda x, y: True, 1280, 720)
    
def test_com_runner():
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / "center_of_mass.sv", proj_path / "hdl" / "divider.sv"]
    build_test_args = ["-Wall"]
    parameters = {}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="center_of_mass",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="center_of_mass",
        test_module="test_com",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    test_com_runner()
