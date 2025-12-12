import cocotb
from cocotb.triggers import Timer
import os
from pathlib import Path
import sys
import numpy as np
import tempfile
import subprocess

from cocotb.clock import Clock
from cocotb.triggers import (
    Timer,
    ClockCycles,
    RisingEdge,
    FallingEdge,
    ReadOnly,
    ReadWrite,
    with_timeout,
    First,
    Join,
)
from cocotb.utils import get_sim_time as gst
from cocotb.runner import get_runner

from PIL import Image

import random


async def reset(rst, clk):
    rst.value = 1
    await ClockCycles(clk, 3)
    rst.value = 0
    await ClockCycles(clk, 2)


class Sprite:
    def __init__(self, x, y, jitter=0):
        self.x = x
        self.y = y
        self.jitter = jitter

    def here(self, x, y, frame):
        return False

    # movement after a frame
    def move(self, scene, frame):
        shift = random.randint(0, 2)
        if shift == 1:
            self.x = max(self.x - random.randint(0, self.jitter), 0)
        elif shift == 2:
            self.x = min(self.x + random.randint(0, self.jitter), scene.w)
        shift = random.randint(0, 2)
        if shift == 1:
            self.y = max(self.y - random.randint(0, self.jitter), 0)
        elif shift == 2:
            self.y = min(self.y + random.randint(0, self.jitter), scene.h)

    def disable_jitter(self):
        self.jitter = 0


class Dot(Sprite):
    def __init__(self, x, y, jitter):
        super().__init__(x, y, jitter)

    def here(self, x, y, frame):
        return self.x == x and self.y == y


class Circle(Sprite):
    def __init__(self, x, y, radius, jitter):
        super().__init__(x, y, jitter)
        self.radius = radius

    def here(self, x, y, frame):
        distance_squared = (self.x - x) ** 2 + (self.y - y) ** 2
        return distance_squared <= self.radius**2


class Ellipse(Sprite):
    def __init__(self, x, y, x_radius, y_radius, jitter):
        super().__init__(x, y, jitter)
        self.x_radius = x_radius
        self.y_radius = y_radius

    def here(self, x, y, frame):
        # Check if the point (x, y) lies within the ellipse using the ellipse equation
        x_term = (x - self.x) ** 2 / self.x_radius**2
        y_term = (y - self.y) ** 2 / self.y_radius**2
        return x_term + y_term <= 1


class Rectangle(Sprite):
    def __init__(self, x, y, width, height, jitter):
        super().__init__(x, y, jitter)
        self.width = width
        self.height = height

    def here(self, x, y, frame):
        half_width = self.width / 2
        half_height = self.height / 2
        return (
            self.x - half_width <= x <= self.x + half_width
            and self.y - half_height <= y <= self.y + half_height
        )


class Scene:
    def __init__(self, name, w, h, frames, sprites, stablize_frame):
        self.name = name
        self.w = w
        self.h = h
        self.frames = frames
        self.sprites = sprites
        self.stablize_frame = stablize_frame

    def __iter__(self):
        self.frame = 0
        return self

    def __next__(self):
        if self.frame > self.frames:
            raise StopIteration
        # compute frame
        frame = [
            [
                any([s.here(x, y, self.frame) for s in self.sprites])
                for x in range(self.w)
            ]
            for y in range(self.h)
        ]
        # update sprite locations
        if self.frame == self.stablize_frame:
            [s.disable_jitter() for s in self.sprites]
        [s.move(self, self.frame) for s in self.sprites]
        self.frame += 1
        return frame


def array_to_image(array):
    img_data = np.array(
        [
            [
                (139, 69, 19)
                if cell == 0
                # Brown color for 0
                else (0, 255, 0)
                if cell == 1
                # Green color for 1
                else (255, 0, 0)  # Bright red color for 2
                for cell in row
            ]
            for row in array
        ],
        dtype=np.uint8,
    )
    img = Image.fromarray(img_data, "RGB")
    img = img.resize((len(array[0]) * 8, len(array) * 8), Image.NEAREST)
    return img


def display_gif_from_arrays(arrays, name, loop=0):
    images = [array_to_image(array) for array in arrays]
    save_path = f"{name}.gif"
    with open(save_path, "wb+") as f:
        images[0].save(
            f,
            format="GIF",
            save_all=True,
            append_images=images[1:],
            duration=len(images) * 10,
            loop=loop,
        )
        subprocess.run(["xdg-open", save_path])


# visually test it
async def sim_scene(dut, scene):
    await ClockCycles(dut.clk_in, 1)
    resulting_frames = []
    for i, frame in enumerate(scene):
        for y, row in enumerate(frame):
            for x, pixel in enumerate(row):
                await FallingEdge(dut.clk_in)
                dut.x_in.value = x
                dut.y_in.value = y
                dut.valid_in.value = pixel == 1
                if x == scene.w - 1 and y == scene.h - 1:
                    dut.tabulate_in.value = 1
                # also see how it reacts when hdmi clock is at different rate
                await FallingEdge(dut.clk_in)
                dut.valid_in.value = 0
                dut.tabulate_in.value = 0
        counter = 0
        # shouldn't take more than 20 cycles to process
        while counter < 40:
            await RisingEdge(dut.clk_in)
            await ReadOnly()
            if dut.processing_out.value == 0:
                break
            else:
                counter += 1
                assert (
                    dut.processing_out.value == 1
                ), "while computing, processing_out should be high"
        if counter == 40:
            assert false, "took too many cycles during the processing cycle, won't have enough time irl"
        dut._log.info(f"frame {i} took {counter} cycles of processing")
        frame = [[1 if p else 0 for p in row] for row in frame]
        if dut.valid_out.value == 1:
            extract_x = lambda i: (dut.x_out.value.integer >> (11 * i)) & (2**11 - 1)
            extract_y = lambda i: (dut.y_out.value.integer >> (10 * i)) & (2**10 - 1)
            for idx in range(4):
                frame[extract_y(idx)][extract_x(idx)] = 2
            dut._log.info("got a valid 4 way com!")
        resulting_frames.append(frame)
        await FallingEdge(dut.clk_in)
    await ClockCycles(dut.clk_in, 1)
    display_gif_from_arrays(resulting_frames, scene.name)


@cocotb.test()
async def test_com(dut):
    cocotb.start_soon(Clock(dut.clk_in, 10, units="ns").start())
    await reset(dut.rst_in, dut.clk_in)
    random.seed(1337)
    dut.x_in.value = 0
    dut.y_in.value = 0
    dut.valid_in.value = 0
    dut.tabulate_in.value = 0
    await sim_scene(
        dut,
        Scene(
            "basic",
            120,
            70,
            10,
            [
                Circle(0, 0, 5, 1),
                Circle(0, 69, 5, 1),
                Circle(119, 0, 5, 1),
                Circle(119, 69, 5, 1),
            ],
            5,
        ),
    )

    await sim_scene(
        dut,
        Scene(
            "long",
            120,
            70,
            30,
            [
                Circle(7, 7, 5, 1),
                Ellipse(7, 63, 6, 8, 1),
                Circle(110, 7, 5, 1),
                Ellipse(110, 63, 8, 6, 1),
            ],
            30,
        ),
    )

    await sim_scene(
        dut,
        Scene(
            "jittery",
            120,
            70,
            10,
            [
                Circle(0, 0, 5, 5),
                Circle(0, 69, 5, 5),
                Circle(119, 0, 5, 5),
                Circle(119, 69, 5, 5),
            ],
            5,
        ),
    )

    await sim_scene(
        dut,
        Scene(
            "skewed",
            120,
            70,
            15,
            [
                Circle(7, 7, 5, 1),
                Ellipse(7, 40, 6, 8, 1),
                Circle(110, 7, 5, 1),
                Ellipse(80, 63, 8, 6, 1),
            ],
            30,
        ),
    )

    await sim_scene(
        dut,
        Scene(
            "noisy",
            120,
            70,
            15,
            [
                Circle(7, 7, 5, 1),
                Ellipse(7, 63, 6, 8, 1),
                Circle(110, 7, 5, 1),
                Ellipse(110, 63, 8, 6, 1),
            ]
            + [
                Dot(random.randint(0, 119), random.randint(0, 69), 2)
                for _ in range(10)
            ],
            30,
        ),
    )


def test_kmeans_runner():
    hdl_toplevel_lang = os.getenv("HDL_TOPLEVEL_LANG", "verilog")
    sim = os.getenv("SIM", "icarus")
    proj_path = Path(__file__).resolve().parent.parent
    sys.path.append(str(proj_path / "sim" / "model"))
    sources = [
        proj_path / "hdl" / "kmeanscom.sv",
        proj_path / "hdl" / "divider.sv",
        proj_path / "hdl" / "pipeline.sv",
    ]
    build_test_args = ["-Wall"]
    parameters = {"THRESHOLD": 3, "WIDTH": 120, "HEIGHT": 70}
    sys.path.append(str(proj_path / "sim"))
    runner = get_runner(sim)
    runner.build(
        sources=sources,
        hdl_toplevel="k_means_4_center_of_mass",
        always=True,
        build_args=build_test_args,
        parameters=parameters,
        timescale=("1ns", "1ps"),
        waves=True,
    )
    run_test_args = []
    runner.test(
        hdl_toplevel="k_means_4_center_of_mass",
        test_module="test_kmeans_com",
        test_args=run_test_args,
        waves=True,
    )


if __name__ == "__main__":
    test_kmeans_runner()
