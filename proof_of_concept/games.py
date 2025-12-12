# -*- coding: utf-8 -*-

import numpy as np
import random

class GameState:
    def getLegalMoves(self):
        raise NotImplementedError()
    
    def playMove(self, move, inplace=False):
        raise NotImplementedError()
    
    def getHeuristic(self):
        raise NotImplementedError()
    
    def maximizingPlayer(self):
        raise NotImplementedError()

    def gameOver(self):
        return len(self.getLegalMoves()) == 0

# abstract node in a game tree.
class GameNode(GameState):
    def __init__(self, childStates, moves, heuristicValue, maximizingPlayer, id=None):
        assert len(childStates) == len(moves)
        assert len(moves) == len(set(moves))
        assert len(childStates) == len(set(childStates))
        self.childStates = childStates
        self.moves = moves
        self.heuristicValue = heuristicValue
        self.onMaximizingPlayer = maximizingPlayer
        self.id = id

    def __repr__(self) -> str:
        return f"Game Node {self.id}"

    def getLegalMoves(self):
        return self.moves.copy()
    
    def playMove(self, move, inplace=False):
        idx = self.moves.index(move)
        child = self.childStates[idx]
        if inplace:
            self.childStates = child.childStates
            self.moves = child.moves
            self.heuristicValue = child.heuristicValue
        return child
    
    def getHeuristic(self):
        return self.heuristicValue
    
    def maximizingPlayer(self):
        return self.onMaximizingPlayer
    
class LeafNode(GameNode):
    def __init__(self, heuristicValue, maximizingPlayer, id=None):
        super().__init__([], [], heuristicValue, maximizingPlayer, id=id)
        
    def __repr__(self) -> str:
        return f"Leaf Node {self.id}"
    
    def getLegalMoves(self):
        return []
    
    def playMove(self, move, inplace=False):
        raise ValueError("no legal moves from leaf node")


# general N x N othello game
class OthelloStateNxN(GameState):
    def __init__(self, N, board = None, turn=2) -> None:
        '''
        0: empty
        1: white
        2: black
        '''
        self.N = N
        if board is not None:
            self.board = board
            if board.shape != (N, N):
                raise ValueError(f"Board must be {N}x{N}")
            if np.sum(board==0) == 0:
                raise ValueError("Board must have at least one empty cell")
        else:
            self.board = np.zeros((N, N), dtype=np.int8)

            # initialize with 4 discs in the center
            self.board[N//2-1, N//2-1] = 1
            self.board[N//2-1, N//2] = 2
            self.board[N//2, N//2-1] = 2
            self.board[N//2, N//2] = 1
        
        self.turn = turn # black starts first
        self.winner = 0
        self.id = None

    def __hash__(self) -> int:
        # 0 empty, 1 white, 2 black, concat all squares. Add a first bit indicating turn
        return hash(int(str(self.turn) + self.board_to_bin(), 2))
    
    def __repr__(self):
        return f"Othello {'max' if self.maximizingPlayer() else 'min'} State, squares left: {np.sum(self.board==0)}"
    
    def board_to_bin(self):
        output = ""
        for i in range(self.N):
            for j in range(self.N):
                output += f"{self.board[i][j]:02b}"
        return output

    def __str__(self) -> str:
        board_str = "Game State:\n"
        for row in self.board:
            for cell in row:
                if cell == 0:
                    board_str += "· "  # Empty cell
                elif cell == 1:
                    board_str += "■ "  # White disc
                elif cell == 2:
                    board_str += "□ "  # Black disc
            board_str += "\n"
        board_str += f"Turn: {'White' if self.turn == 1 else 'Black'}\n"
        board_str += f"Score: White {np.sum(self.board == 1)} - Black {np.sum(self.board == 2)}\n"
        if self.gameOver():
            board_str += f"Game over! Winner is {'White' if self.winner == 1 else 'Black' if self.winner == 2 else 'Tie'}"
        return board_str

    def copy(self):
        return OthelloStateNxN(N=self.N, board=self.board.copy(), turn=self.turn)

    def getScores(self) -> tuple:
        white_score = np.sum(self.board == 1)
        black_score = np.sum(self.board == 2)
        return white_score, black_score  

    def playMove(self, move, inplace=False) -> None:
        '''
        Check if legal, flip discs, add the new disc, change turns
        '''
        x, y = move
        if not self.isLegalMove(x, y):
            raise ValueError("Illegal move")
        
        new_state = self.copy()
        new_state.flipDiscs(x, y)
        new_state.board[x, y] = self.turn
        new_state.turn = 3 - self.turn

        # check that the next player to go has a legal move.
        if len(new_state.getLegalMoves()) == 0:
            new_state.turn = 3 - new_state.turn # switch back to the previous player
            if len(new_state.getLegalMoves()) == 0:
                # game over - no player has a legal move
                white_score, black_score = new_state.getScores()
                if white_score > black_score:
                    new_state.winner = 1
                elif black_score > white_score:
                    new_state.winner = 2
                else:
                    new_state.winner = 0
        if inplace:
            self.board = new_state.board
            self.turn = new_state.turn
            self.winner = new_state.winner
        return new_state

    def flipDiscs(self, x: int, y: int) -> None:
        '''
        Assuming a disc of the current turn is about to be played at x, y, flip all discs that are flanked
        '''
        flipped_something = False
        for i in range(-1, 2):
            for j in range(-1, 2):
                if i == 0 and j == 0:
                    continue
                # follow this direction until we find either a disc of the same color or an empty cell
                visited = [] # store squares we have visited on this line
                for step in range(1, self.N):
                    nx, ny = x + i * step, y + j * step
                    if nx < 0 or nx >= self.N or ny < 0 or ny >= self.N:
                        break # out of bounds
                    if self.board[nx, ny] == 0:
                        break # empty cell
                    if step == 1 and self.board[nx, ny] == self.turn:
                        break # same color with no opposing discs in between
                    if (self.board[nx, ny] == self.turn):
                        for (v_i, v_j) in visited: # found a chain of opposing discs ending in our color! Flip the visited discs
                            self.board[v_i, v_j] = self.turn
                        flipped_something = True
                        break 
                    visited.append((nx, ny)) # this is an opposing disc that we might flip
        assert flipped_something, f"No discs were flipped, so this move wasnt legal: {x}, {y} on {self.turn} turn in state {str(self.board)}"
        
    def isLegalMove(self, x: int, y: int) -> bool:
        if self.board[x, y] != 0:
            return False
        
        # check all 8 directions
        for i in range(-1, 2):
            for j in range(-1, 2):
                if i == 0 and j == 0:
                    continue
                # follow this direction until we find either a disc of the same color or an empty cell
                for step in range(1, self.N):
                    nx, ny = x + i * step, y + j * step
                    if nx < 0 or nx >= self.N or ny < 0 or ny >= self.N:
                        break # out of bounds
                    if self.board[nx, ny] == 0:
                        break # empty cell
                    if step == 1 and self.board[nx, ny] == self.turn:
                        break # same color with no opposing discs in between
                    if (self.board[nx, ny] == self.turn):
                        return True # found a chain of opposing discs ending in our color
        return False

    def getLegalMoves(self) -> list:
        legal_moves = []
        for i in range(self.N):
            for j in range(self.N):
                if self.isLegalMove(i, j):
                    legal_moves.append((i, j))
        return legal_moves
    
    def getLegalMoveArray(self) -> np.array:
        legal_moves = np.zeros((self.N, self.N), dtype=np.int8)
        for i in range(self.N):
            for j in range(self.N):
                if self.isLegalMove(i, j):
                    legal_moves[i, j] = 1
        return legal_moves

    def getHeuristic(self):
        return self.getScores()[0] - self.getScores()[1]
    
    def maximizingPlayer(self):
        return self.turn == 1
    
# Othello 4x4 state
class OthelloTinyState(OthelloStateNxN):
    def __init__(self, board=None, **kwargs) -> None:
        super().__init__(N=4, board=board, **kwargs)

    def copy(self):
        return OthelloTinyState(self.board.copy())

# Othello 8x8 game state
class OthelloState(OthelloStateNxN):
    def __init__(self, board=None, **kwargs) -> None:
        super().__init__(N=8, board=board, **kwargs)

    def copy(self):
        return OthelloState(self.board.copy(), turn=self.turn)
    




    # more testing and specific functions

SPLIT_ENDGAME_SEED=930
# makes an endgame where white to move, 2 legal moves, one wins and one loses, game is fully determined after.

def othelloStateFromBinBoard(board, turn):
    '''
    accept board as a binary number (2 bits per square, row major order, 00=empty, 01=white, 10=black)
    turn = 1 for white, 2 for black
    '''
    N = int(np.sqrt(len(board)//2))
    board_array = np.zeros((N, N), dtype=np.int8)
    for i in range(N):
        for j in range(N):
            board_array[i, j] = int(board[i*N*2 + j*2:i*N*2 + j*2 + 2], 2)
    return OthelloStateNxN(N, board=board_array, turn=turn)

def othelloStateFromBoard(board, turn):
    lines = board.strip().split('\n')
    N = len(lines)
    symbol_to_value = {'□': 2, '·': 0, '■': 1}
    board = []
    for line in lines:
        row = []
        symbols = list(line.strip().replace(' ', ''))
        for symbol in symbols:
            value = symbol_to_value.get(symbol)
            if value is None:
                raise ValueError(f"Unknown symbol '{symbol}' in board print.")
            row.append(value)
        board.append(row)
    board_array = np.array(board, dtype=np.int8)
    return OthelloStateNxN(N, board=board_array, turn=turn)

def play_random_moves(state, n_moves):
    for m in range(n_moves):
        if state.gameOver():
            break
        state.playMove(random.choice(state.getLegalMoves()), inplace=True)
    return state

def random_endgame(seed=None):
    if seed is None:
        seed = random.randint(0, 1000)
    random.seed(seed)
    print("random seed: ", seed)
    state = GameState()
    for m in range(58):
        if len(state.getLegalMoves()) == 2 and m>50:
            break
        state.playMove(*random.choice(state.getLegalMoves()), inplace=True)
    return state

def split_endgame(seed=SPLIT_ENDGAME_SEED):
    s = random_endgame(seed=seed)
    # the state has two moves. play both
    s1 = s.playMove(moves[0])
    s2 = s.playMove(moves[1])

    print(s)

    moves = s.getLegalMoves()
    print("Turn: ", s.turn)
    print("Moves:", moves)

    # play both to completion, and ensure that only one legal move exists at each state
    for m in range(10):
        if s1.game_over:
            break
        assert len(s1.allLegalMoves()) <= 1
        s1.playMove(*(s1.allLegalMoves()[0]))

    for m in range(10):
        if s2.game_over:
            break
        assert len(s2.allLegalMoves()) <= 1
        s2.playMove(*(s2.allLegalMoves()[0]))

    print(s1)
    print(s2)
    print("Random seed: ", seed)
    return s

def wikiGameTree():
    leaf1 = LeafNode(5, True, id=1)
    leaf2 = LeafNode(6, True, id=2)
    node3 = GameNode([leaf1, leaf2], [1, 2], 0, False, id=3)

    leaf4 = LeafNode(7, True, id=4)
    leaf5 = LeafNode(4, True, id=5)
    leaf6 = LeafNode(5, True, id=6)
    node7 = GameNode([leaf4, leaf5, leaf6], [4, 5, 6], 0, False, id=7)

    node8 = GameNode([node3, node7], [3, 7], 0, True, id=8)

    leaf9 = LeafNode(3, True, id=9)
    node10 = GameNode([leaf9], [9], 0, False, id=10)
    node11 = GameNode([node10], [10], 0, True, id=11)

    # leftmose upper child
    node12 = GameNode([node8, node11], [8, 11], 0, False, id=12)


    leaf13 = LeafNode(6, True, id=13)
    node14 = GameNode([leaf13], [13], 0, False, id=14)

    leaf15 = LeafNode(6, True, id=15)
    leaf16 = LeafNode(9, True, id=16)
    node17 = GameNode([leaf15, leaf16], [15, 16], 0, False, id=17)

    node18 = GameNode([node14, node17], [14, 17], 0, True, id=18)

    leaf19 = LeafNode(7, True, id=19)
    node20 = GameNode([leaf19], [19], 0, False, id=20)
    node21 = GameNode([node20], [20], 0, True, id=21)

    # middle uppermost child
    node22 = GameNode([node18, node21], [18, 21], 0, False, id=22)


    leaf23 = LeafNode(5, True, id=23)
    node24 = GameNode([leaf23], [23], 0, False, id=24)
    node25 = GameNode([node24], [24], 0, True, id=25)

    leaf26 = LeafNode(9, True, id=26)
    leaf27 = LeafNode(8, True, id=27)
    node28 = GameNode([leaf26, leaf27], [26, 27], 0, False, id=28)

    leaf29 = LeafNode(6, True, id=29)
    node30 = GameNode([leaf29], [29], 0, False, id=30)

    node31 = GameNode([node28, node30], [28, 30], 0, True, id=31)

    # rightmost uppermost child
    node32 = GameNode([node25, node31], [25, 31], 0, False, id=32)


    # root
    root = GameNode([node12, node22, node32], [12, 22, 32], 0, True, id=0)
    return root
