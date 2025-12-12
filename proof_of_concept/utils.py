def cond_print(verbose_level, min_level, str):
    if verbose_level >= min_level:
        print(str)

def index_or_default(arr, inds, default):
    '''
    try to index into the arr like
    arr[inds[0]][inds[1]]...[inds[-1]]
    if any fail, return default
    '''
    try:
        for ind in inds:
            arr = arr[ind]
        return arr
    except:
        return default
    
