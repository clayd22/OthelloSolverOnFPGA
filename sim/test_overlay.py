import cocotb
import os
import sys
from math import log
import logging
from pathlib import Path
from cocotb.clock import Clock
from cocotb.triggers import Timer, ClockCycles, RisingEdge, FallingEdge, ReadOnly,with_timeout
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner
import random
from PIL import Image
import numpy as np

# Get the absolute path of the parent directory
project_root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))

# Add the parent directory to sys.path
if project_root not in sys.path:
    sys.path.append(project_root)

import proof_of_concept.games as games
import proof_of_concept.solvers as solvers

'''
Overlay looks like this:
input wire clk_in,
input wire rst_in,

// Video input signals
input wire [23:0]   video_in,    // 24-bit RGB video input
input wire [10:0] hcount_in,
input wire [9:0]  vcount_in,
input wire valid_in,
// don't use for now
input wire tabulate_in,

input wire [0:2*N*N-1]   board_in,    // the current state of the game board. row major order, leftmost bit to rightmost bit. 00 no piece, 01 white, 10 black

// the below signals can only be possibly updated when a new frame hits
input wire [10:0] board_x_left_in, // coords of the edges of the board
input wire [10:0] board_x_right_in,
input wire [9:0] board_y_top_in,
input wire [9:0] board_y_bottom_in,
input wire [10:0] x_space_in,
input wire [9:0] y_space_in,
input wire board_boundary_valid_in,

input wire [$clog2(N)-1:0] potential_piece_row_in, // Coords of the piece being potentially played 
input wire [$clog2(N)-1:0] potential_piece_col_in, 
input wire potential_piece_valid_in, // 1 if the move will be legal, 0 otherwise

// valid move, these signals need to be held
input wire move_valid_in,
input wire solver_working_in,

// Video output signals
output logic [23:0]   video_out   // 24-bit RGB video output
'''
def np_array_to_packed(arr, element_width):
    arr1d = [int(i) for row in arr for i in row]
    binary_string = ''
    for i in arr1d:
        binary_string += f'{i:0{element_width}b}'
    return int(binary_string, 2)

def image_to_24bit_arr(image_path):
    '''
    read an image and convert it to a pixel array
    '''
from PIL import Image
import numpy as np
import os

def image_to_24bit_arr(image_path):
    '''
    Read an image and convert it to a pixel array.
    If the file does not exist, generate a 30x20 image alternating purple and yellow stripes.
    '''
    # print(f"File '{image_path}' does not exist. Generating a 30x20 image with alternating purple and yellow stripes.")
    stripe_height = 4
    width, height = 500, 250
    # width, height = 100, 70
    pixel_arr = []
    
    for y in range(height):
        row = []
        for x in range(width):
            if (y // stripe_height) % 2 == 0:
                pixel = (128 << 16) | (0 << 8) | 128
            else:
                pixel = (255 << 16) | (255 << 8) | 0
            row.append(pixel)
        pixel_arr.append(row)
    
    img = Image.new('RGB', (width, height))
    for y in range(height):
        for x in range(width):
            img.putpixel((x, y), pixel_arr[y][x])
    img.save(image_path)
    
    # If the file exists, load and process it
    im = Image.open(image_path)
    pixel_arr = []
    for y in range(im.height):
        row = []
        for x in range(im.width):
            pixel = im.getpixel((x, y))
            # Convert pixel to 24-bit RGB
            pixel = (pixel[0] << 16) | (pixel[1] << 8) | pixel[2]
            row.append(pixel)
        pixel_arr.append(row)
    
    return np.array(pixel_arr)


def bit24_array_to_image(pixel_array):
    # make the pixel_array into an image to look at.
    if pixel_array.dtype != np.uint8 or pixel_array.ndim == 2:
        # Extract RGB channels from packed 24-bit integers
        red = (pixel_array >> 16) & 0xFF
        green = (pixel_array >> 8) & 0xFF
        blue = pixel_array & 0xFF

        # Stack the channels to create an image array
        pixel_array = np.stack((red, green, blue), axis=-1).astype('uint8')

    # Convert the NumPy array to a PIL Image
    im = Image.fromarray(pixel_array, mode='RGB')
    return im

NO_PIXEL = 0xdeadbeefcafebabe

async def send_and_read_pixel(dut, pixel, hcount, vcount):
    '''
    send a 24-bit color to the dut
    '''
    await FallingEdge(dut.clk_in) # set the data on the falling edge, so the sample happens midway through
    if pixel == NO_PIXEL:
        dut.valid_in.value = 0
        dut.hcount_in.value = 1280
    else: 
        dut.valid_in.value = 1
        dut.video_in.value = pixel # pixel should already by 24 bit RGB
        dut.hcount_in.value = int(hcount)
    dut.vcount_in.value = int(vcount)
    await RisingEdge(dut.clk_in)
    await ReadOnly()
    out = dut.video_out.value.integer
    return out


async def send_image(dut, image_path, piece_row, piece_col, game_state):
    '''
    send the image as an array of pixels. send in order of row-major with sync periods. 
    '''
    video_in = image_to_24bit_arr(image_path)
    height, width = video_in.shape
    hcount_in = np.tile(np.arange(width), height)
    vcount_in = np.repeat(np.arange(height), width)

    print(f'sending test image at {image_path} with shape {video_in.shape}')
    board_x_left = 2
    board_x_right = width - 5
    board_y_top = 3
    board_y_bottom = height - 5

    outputs = np.zeros_like(video_in)

    await FallingEdge(dut.clk_in)
    dut.tabulate_in.value = 0
    await ClockCycles(dut.clk_in, 10)
    await FallingEdge(dut.clk_in)
    dut.tabulate_in.value = 1
    await ClockCycles(dut.clk_in, 1)
    dut.tabulate_in.value = 0
    await ClockCycles(dut.clk_in, 10)
    await FallingEdge(dut.clk_in)
    dut.board_x_left_in.value = board_x_left
    dut.board_x_right_in.value = board_x_right
    dut.board_y_top_in.value = board_y_top
    dut.board_y_bottom_in.value = board_y_bottom
    dut.x_space_in.value = (board_x_right - board_x_left) // 8
    dut.y_space_in.value = (board_y_bottom - board_y_top) // 8
    print(f'wtf {(board_x_right - board_x_left) // 8} {(board_y_bottom - board_y_top) // 8} {board_y_bottom} {board_y_top}')
    dut.board_boundary_valid_in.value = 1
    dut.potential_piece_row_in.value = piece_row
    dut.potential_piece_col_in.value = piece_col
    dut.potential_piece_x_in.value = board_x_left
    dut.potential_piece_y_in.value = board_y_top
    dut.potential_piece_valid_in.value = 1
    dut.board_in.value = int(game_state.board_to_bin(), 2)
    await FallingEdge(dut.clk_in)
    dut.board_boundary_valid_in.value = 0
    dut.potential_piece_valid_in.value = 0
    # dut.move_valid_in = 1
    await ClockCycles(dut.clk_in, 10)

    print(f"HCOUNT VALID WIDTH {width}, VCOUNT VALID HEIGHT {height}")
    for vcount in range(height):
        for hcount in range(width):
            p = int(video_in[vcount][hcount])
            # print(f'sending pixel {p} at ({hcount}, {vcount})')
            outputs[vcount][hcount] = await send_and_read_pixel(dut, p, hcount, vcount)
        # hsync region for one pixel
        print('sending 1 pixel of hsync for row', vcount)
        await send_and_read_pixel(dut, NO_PIXEL, hcount + 1, vcount)

    # vsync region for one line
    print(f'sending {width} pixels of vsync')
    for hcount in range(width):
        await send_and_read_pixel(dut, NO_PIXEL, hcount, vcount+1)

    # intersection of vsync and hsync
    await send_and_read_pixel(dut, NO_PIXEL, hcount+1, vcount+1)
    print('done sending test image')
    return outputs

async def reset(dut):
    dut._log.info("resetting...")
    dut.rst_in.value = 1
    await ClockCycles(dut.clk_in, 5)
    dut.rst_in.value = 0
    await ClockCycles(dut.clk_in, 5)

@cocotb.test()
async def test_module(dut):
    """cocotb test for overlay"""
    cocotb.start_soon(Clock(dut.clk_in, 10, units="ns").start())
    await reset(dut)

    
    s = games.OthelloState()
    outputs = await send_image(dut, "overlay_checker.png", 7, 7, s)
    print(f"Found outputs with shape {outputs.shape}")

    # make the outputs into an image to look at.
    print("saving to output.png")
    print(outputs)
    im = bit24_array_to_image(outputs)
    # new_width = im.width * 10
    # new_height = im.height * 10
    new_width = im.width
    new_height = im.height
    im = im.resize((new_width, new_height), Image.NEAREST)
    im.save("output.png")

    
def is_runner():
    """overlay Tester."""
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [proj_path / "hdl" / "overlay.sv", proj_path / "hdl" / "pipeline.sv"]
    build_test_args = ["-Wall"]
    parameters = {'N':8}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="overlay",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale = ('1ns','1ps'),
        waves=True
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="overlay",
        test_module="test_overlay",
        test_args=run_test_args,
        waves=True
    )

if __name__ == "__main__":
    is_runner()

