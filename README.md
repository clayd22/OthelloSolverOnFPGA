# FPGA Implementation of Othello

A full paper on the project can be found [here](docs/Othello_Final_Report.pdf).

A youtube video explaining and showcasing the project can be found [here](https://youtu.be/4q_LQUODgKs?si=Nwi-qKYuxxSDVL-m).

## Abstract

We present an FPGA implementation of the classic game Othello. Given 4 corners to represent the board boundary and 1 game piece for the player, the FPGA projects the board and game state onto an HD live video feed in an augmented reality fashion. Internally, the solver engine implements the alpha-beta minimax algorithm to find the optimal move up to a certain depth, capable of responding nearly instantly while still easily beating strong players. We implement the design on a Real Urbana FPGA with an OV5460 camera and an HDMI monitor running at 1280x720. We evaluate its performance based on human player feedback and ability against online bots.

## Overview

Many FPGA projects revolve around image and live video processing. FPGAs are also ideal for accelerating computation for many classic algorithms. We combine these two features in our project Othello. The FPGA hardware recreates a live projection of an Othello board based on player-determined boundaries and concurrently accelerates an alpha-beta minimax search. The player only needs 1 game piece to experience Othello against a challenging but responsive computer opponent.

### Player Experience

Below are some sample images of the intended player experience:

![Sample Overview of Player Experience](docs/Othello%20Final%20Report/real_life.jpg)
![Sample Overview of Player Experience](docs/Othello%20Final%20Report/valid_move.png)
![Sample Overview of Player Experience](docs/Othello%20Final%20Report/invalid_move.png)
![Sample Overview of Player Experience](docs/Othello%20Final%20Report/game_over.png)

### Block Diagram

The following is the block diagram of the overall FPGA design:

![Block Diagram of Overall Design](docs/Othello%20Final%20Report/fpga%20diagram%20othello%20overview.jpg)

### Suggested Settings

Camera filter settings:
F0 90 Cr, use bright red for corners
F0 a0 Cb, use bright light blue for player piece
