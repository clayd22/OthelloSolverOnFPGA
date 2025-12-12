import numpy as np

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

PRIORITY_MAP_4x4 = [
    [1, 2, 2, 1],
    [2, 0, 0, 2],
    [2, 0, 0, 2],
    [1, 2, 2, 1],
]

def indices_to_mask(indices, N):
    mask = np.zeros((N, N), dtype=int)
    for x, y in indices:
        mask[x, y] = 1
    return mask

def get_priority_map(N):
    if N == 8:
        return PRIORITY_MAP_8x8
    elif N == 6:
        return PRIORITY_MAP_6x6
    elif N == 4:
        return PRIORITY_MAP_4x4
    else:
        raise ValueError(f"Priority map not defined for N={N}")
    



def generate_order_list(priority_map, legal_mask=None):
    '''
    Given a map which assigns non-unique priorities to all squares, return a mask which has all unique priorities
    '''
    max_priority = np.max(priority_map)
    #  make the priority map have -1 where the move is illegal (legal_mask=0)
    if legal_mask is not None:
        priority_map = np.where(legal_mask, priority_map, -1*np.ones_like(priority_map))
    order = []
    for i in range(max_priority+1):
        indices = list(zip(*np.where(priority_map == i*np.ones_like(priority_map))))
        order += indices

    return order

def generate_order_map(priority_map):
    order_list = generate_order_list(priority_map)
    order_map = np.zeros_like(priority_map)
    for i, (x, y) in enumerate(order_list):
        order_map[x, y] = i
    return order_map

def order_list_to_bits(order_list):
    '''
    Given a list of (x, y) coordinates, return an integer whose binary representation encodes the coordinates in order.
    LSB (right end) is the first priority.
    '''
    N = max(max(x, y) for x, y in order_list)+1
    bits_per_coord = np.log2(N-1).astype(int) + 1
    bits = ''
    for x, y in order_list:
        bits = bin(x)[2:].zfill(bits_per_coord) + bits
        bits = bin(y)[2:].zfill(bits_per_coord) + bits
    return int(bits, 2)

def get_ith_coord(bit_order, index, N):
    '''
    Given a binary representation of a list of coordinates, return the coordinate at the given index.
    '''
    bits_per_coord = np.log2(N-1).astype(int) + 1
    num_coords = (len(bin(bit_order))-2)//(2*bits_per_coord)
    relevant_bits = bit_order >> (2*index*bits_per_coord)
    y = (relevant_bits >> bits_per_coord) & (2**bits_per_coord-1)
    x = relevant_bits & (2**bits_per_coord-1)
    return x, y


def generate_order_bits(priority_map, legal_mask):
    order = generate_order_list(priority_map, legal_mask)
    bits = order_list_to_bits(order)
    return bits

def generate_hard_code_mapping(priority_map):
    '''
    PRIORITY_MAP_4x4 = [
        [1, 2, 2, 1],
        [2, 0, 0, 2],
        [2, 0, 0, 2],
        [1, 2, 2, 1],
    ]

    For each number from 0 to N*N-1, give the coordinates of the square with that priority.
    Instead of using a logic, just hard code these coords into parameters.
    
    IN MOVE SORTER MODULE:
    iterate through numbers ind_to_search...N*N-1. For each number:
        lookup the square with that priority
        look up the legality using coords
        If legal, add one to the count
        if count == ind_to_search, return the coordinates
    '''

    N = len(priority_map)
    order_list = generate_order_list(priority_map)
#     for i in range(N**2):
#         row, col = order_list[i]
#         print(f'''{i}: begin
#     legal_priority_order[{i}] = legal_moves[{row*N+col}];
# end''')
    for i in range(N**2):
        row, col = order_list[i]
        print(f'''{i}: begin
    move_row = {row};
    move_col = {col};
end''')

        