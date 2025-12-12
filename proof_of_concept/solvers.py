import numpy as np
import random
import time
import os
import sys
import matplotlib.pyplot as plt


# Get the absolute path of the parent directory
project_root = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))

# Add the parent directory to sys.path
if project_root not in sys.path:
    sys.path.append(project_root)

from proof_of_concept.utils import index_or_default, cond_print
import proof_of_concept.games as games

# A=0, B=1, C=2, D=3, E=4, F=5, G=6, H=7, I=8, J=9
PRIORITY_MAP_8x8 = [
    [1, 8, 2, 4, 4, 2, 8, 1],
    [8, 9, 7, 6, 6, 7, 9, 8],
    [2, 7, 3, 5, 5, 3, 7, 2],
    [4, 6, 5, 0, 0, 5, 6, 4],
    [4, 6, 5, 0, 0, 5, 6, 4],
    [2, 7, 3, 5, 5, 3, 7, 2],
    [8, 9, 7, 6, 6, 7, 9, 8],
    [1, 8, 2, 4, 4, 2, 8, 1],
]

PRIORITY_MAP_6x6 = [
    [1, 4, 2, 2, 4, 1],
    [4, 5, 3, 3, 5, 4],
    [2, 3, 0, 0, 3, 2],
    [2, 3, 0, 0, 3, 2],
    [4, 5, 3, 3, 5, 4],
    [1, 4, 2, 2, 4, 1],
]

def sort_moves6x6(moves):
    '''
    Sort moves based on the position of the move according to a preset map.
    Corner moves are highest priority... see https://ieeexplore.ieee.org/document/1393254 for details.
    '''
    # lookup each move's priority in a table
    priorities = [PRIORITY_MAP_6x6[move[0]][move[1]] for move in moves]
    # sort moves by low priority values
    return [x for _, x in sorted(zip(priorities, moves), key=lambda pair: pair[0])]

def sort_moves8x8(moves):
    '''
    Sort moves based on the position of the move according to a preset map.
    Corner moves are highest priority... see https://ieeexplore.ieee.org/document/1393254 for details.
    '''
    # lookup each move's priority in a table
    priorities = [PRIORITY_MAP_8x8[move[0]][move[1]] for move in moves]
    # sort moves by low priority values
    return [x for _, x in sorted(zip(priorities, moves), key=lambda pair: pair[0])]
    
def sort_moves(moves, N):
    if N == 6:
        return sort_moves6x6(moves)
    elif N == 8:
        return sort_moves8x8(moves)
    else:
        return moves

def minimax_recursive(state, depth):
    if depth == 0 or state.gameOver():
        return None, state.getHeuristic()
    
    best_move = None
    if state.maximizingPlayer():
        best_score = -np.inf
        for move in state.getLegalMoves():
            childState = state.playMove(move)
            _, score = minimax_recursive(childState, depth-1)
            best_score = max(best_score, score)
            best_move = move if score == best_score else best_move
        return best_move, best_score
    else:
        best_score = np.inf
        for move in state.getLegalMoves():
            childState = state.playMove(move)
            _, score = minimax_recursive(childState, depth-1)
            best_score = min(best_score, score)
            best_move = move if score == best_score else best_move
        return best_move, best_score
    
def minimax_stack(start_state, depth, verbose_level=0):
    '''
    Instead of using recursion, store a stack of states to search.
    '''
    stack = [(start_state, depth, False)]  # False = to visit (add children to stack), True = to process (all children processed)

    #instead of a hash map, use a stack for the node values. 
    # When processing a leaf node: append value
    # When processing a non-leaf: find the number of children C. take the C rightmost values from the stack. Min or max these depending on turn
    values_stack = [] 
    best_move=None
    num_visited = 0

    cond_print(verbose_level, 1, f"Starting state: \n{start_state}")
    start_time = time.time()

    while len(stack) > 0:
        cond_print(verbose_level, 2, f"popping off stack: {stack}")
        s, d, to_process = stack.pop() # DFS -> FIFO, pop and add to end

        if to_process: # children done.
            moves = s.getLegalMoves()
            C = len(moves)
            child_values = values_stack[-C:]
            values_stack = values_stack[:-C]
            cond_print(verbose_level, 2, f"Processing node with {C} children")
            if s.maximizingPlayer():
                if d == depth: # root node
                    cond_print(verbose_level, 2, f"Root node, moves: {zip(moves, child_values)}")
                    best_move = moves[np.argmax(child_values)]
                values_stack.append(max(child_values))
            else: # minimizing player
                if d == depth: # root node
                    cond_print(verbose_level, 2, f"Root node, children: {zip(moves, child_values)}")
                    best_move = moves[np.argmin(child_values)]
                values_stack.append(min(child_values))
        else: 
            num_visited += 1
            moves = s.getLegalMoves()
            if d == 0 or len(moves)==0: # leaf, given our depth
                cond_print(verbose_level, 2, f"Visiting leaf node with {len(moves)} children at depth {d}")
                values_stack.append(s.getHeuristic())
                continue # no children

            # put the current node to process on the stack, under children
            # print("appending self node to process to stack.")
            stack.append((s, d, True))
            cond_print(verbose_level, 2, f"Visting Node, adding {len(moves)} children to stack with depth {d-1}")

            for move in reversed(moves): # reverse order so children are visited in the same order as this list.
                new_state = s.playMove(move)
                stack.append((new_state, d-1, False))
    assert len(values_stack) == 1, f"Expected only one value in stack, got {values_stack}"
    cond_print(verbose_level, 1, f"Visited {num_visited} nodes. Time taken: {time.time() - start_time}")

    return best_move, values_stack[0]


def alpha_beta_stack(start_state, depth, sorting=True, verbose_level=0):
    '''
    minimax with alpha beta pruning.
    Instead of using recursion, store a stack of states to search.
    use the stack to also store local variables.
    return best move, value
    '''
    start_time = time.time()
    num_visited = 0
    max_stack_size = 0
    cycles = 0
    first_visits = 0
    revisits = 0

    revisit_call = False # true if being called by the same node after visiting a child
    best_root_move = None
    curr_root_move = None
    value=None

    # state, depth, value, alpha, beta, moves remaining to visit, revisit call
    stack = [[start_state, 0, None, -np.inf, np.inf, [], revisit_call]]
    while len(stack) > 0:
        cycles += 1
        max_stack_size = max(max_stack_size, len(stack))
        cond_print(verbose_level, 2, f"\nSTACK: {stack}")
        s, d, pop_value, pop_alpha, pop_beta, moves, revisit_call = stack.pop() 
        cond_print(verbose_level, 2, f"POPPING {s} for {'revisit' if revisit_call else 'visit'}")
        cond_print(verbose_level, 2, f"POPPED: alpha: {pop_alpha}, beta: {pop_beta}, value: {pop_value}")
        cond_print(verbose_level, 2, f"LOCAL value: {value}")

        if revisit_call: # we are revisiting the node after visiting a child
            revisits += 1
            if s.maximizingPlayer():
                if value <= pop_value: # child move is NOT an improvement
                    value = pop_value # revert to our revisit call values
                elif d == 0: 
                    cond_print(verbose_level, 2, f"Root node best move: {curr_root_move}")
                    best_root_move = curr_root_move # save best move if we are at the root
                
                if value > pop_beta: # beta cutoff, skip other children
                    cond_print(verbose_level, 2, f"BETA CUTOFF HIT")
                    continue
                pop_alpha = max(pop_alpha, value)
            else:
                if value >= pop_value: # child move is NOT an improvement
                    value = pop_value
                elif d == 0: 
                    cond_print(verbose_level, 2, f"Root node best move: {curr_root_move}")
                    best_root_move = curr_root_move # save best move if we are at the root
                if value < pop_alpha:
                    cond_print(verbose_level, 2, f"ALPHA CUTOFF HIT")
                    continue
                pop_beta = min(pop_beta, value)
            
            if len(moves) > 0: # there are more children to visit
                move = moves.pop(0) 
                if d == 0:
                    curr_root_move = move 
                    cond_print(verbose_level, 2, f"Root node curr move: {curr_root_move}")
                stack.append([s, d, value, pop_alpha, pop_beta, moves, True]) # revisit call
                stack.append([s.playMove(move), d+1, None, pop_alpha, pop_beta, [], False]) # visit next child
            else:
                cond_print(verbose_level, 2, f"Finished visiting all children, value: {value}")
        else: # first time visiting node
            first_visits += 1
            num_visited += 1
            moves = s.getLegalMoves()
            if sorting:
                moves = sort_moves(moves, s.N) # sort moves based on priority

            if d == depth or len(moves)==0: # leaf node
                value = s.getHeuristic()
                continue
            
            value = -np.inf if s.maximizingPlayer() else np.inf
            move = moves.pop(0)
            if d == 0:
                curr_root_move = move
                cond_print(verbose_level, 2, f"Root node curr move: {curr_root_move}")
            stack.append([s, d, value, pop_alpha, pop_beta, moves, True]) # revisit call
            stack.append([s.playMove(move), d+1, None, pop_alpha, pop_beta, [], False]) # visit first child
    cond_print(verbose_level, 1, f"Time taken: {time.time() - start_time} seconds, visited {num_visited} nodes, {first_visits} first visits, {revisits} revisits, max stack size: {max_stack_size}, cycles taken: {cycles}, FPGA time: {estimate_FPGA_time(num_visited)} seconds")
    return best_root_move, value, num_visited, cycles


def playMinimaxMove(state, depth, inplace=False):
    move, _ = minimax_stack(state, depth)
    state.playMove(move, inplace=inplace)

def playAlphaBetaMove(state, depth, inplace=False):
    move, eval = alpha_beta_stack(state, depth)
    state.playMove(move, inplace=inplace)
    print(state)
    print("Eval: ", eval)

def playRandomMove(state, inplace=False):
    move = random.choice(state.getLegalMoves())
    state.playMove(move, inplace=inplace)

def max_legal_moves_random_playouts(state, num_playouts):
    max_legal_moves = 0

    for _ in range(num_playouts):
        current_state = state.copy()
        current_max_legal_moves = 0

        while not current_state.gameOver():
            legal_moves = current_state.getLegalMoves()
            current_max_legal_moves = max(current_max_legal_moves, len(legal_moves))
            if legal_moves:
                move = random.choice(legal_moves)
                current_state.playMove(move, inplace=True)

        max_legal_moves = max(max_legal_moves, current_max_legal_moves)

    return max_legal_moves

def estimate_FPGA_time(visits):
    nanos = visits * 4 * 12.5
    seconds = nanos / 1e9
    return seconds

def profile_num_legal_moves(moves_left, num_tests):
    '''
    play random moves from the start state until there are moves_left moves left.
    Then, find the number of legal moves.
    Repeat num_tests times and average.
    '''
    total_legal_moves = 0
    for _ in range(num_tests):
        state = games.OthelloStateNxN(8)
        for i in range(60- moves_left):
            if state.gameOver():
                print("Game over: No legal moves")
                print(state)
                break
            move = random.choice(state.getLegalMoves())
            state.playMove(move, inplace=True)
            # print(state)
        total_legal_moves += len(state.getLegalMoves())
    return total_legal_moves / num_tests

def plot_branching_factors(num_tests):
    '''
    For each i from 0 to 60, profile_num_legal_moves(i, num_tests) and plot results against i.
    '''
    x = list(range(1, 61))
    y = []
    for i in x:
        print(i)
        y.append(profile_num_legal_moves(i, num_tests))
    plt.plot(x, y)
    plt.xlabel("Moves left")
    plt.ylabel("Average legal moves")
    plt.title("Average legal moves vs moves left")
    plt.show()

def optimal_depth(seconds, moves_left):
    '''
    Given a time limit and the number of moves left, estimate the optimal depth to search to.
    '''
    branching_factor = profile_num_legal_moves(moves_left, 10)
    nanos = seconds * 1e9
    visits = nanos / (4 * 12.5)

    # find the depth such that visits = branching_factor^depth
    depth = np.log(visits) / np.log(branching_factor)
    return depth