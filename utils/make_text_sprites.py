from PIL import Image, ImageDraw, ImageFont

def image_to_bitstream(image):
    '''
    Convert a Pillow image to a bitstream of 0s and 1s.
    A pixel is 0 if it's black, 1 otherwise.
    Returns a string of bits.
    '''
    # Ensure the image is in grayscale (L mode)
    grayscale_image = image.convert("L")

    # Get pixel data
    pixel_data = grayscale_image.load()

    # Create the bitstream
    bitstream = ""
    for y in range(grayscale_image.height):
        for x in range(grayscale_image.width):
            # Check if the pixel is black (value 0 in grayscale)
            bit = '00' if pixel_data[x, y] == 0 else '01'
            bitstream += bit + '\n'
    return bitstream

 

def generate_digit_column(output_path):
    '''
    Generate an image with a column of digits (0 to 9), each in a box of height 50.
    Save the generated image to the specified path.
    '''
    # Define dimensions and properties
    box_height = 96
    box_width = 192
    num_digits = 65
    font_size = 80

    # Calculate total image height
    image_height = num_digits * box_height
    image_width = box_width

    # Create a blank image with white background
    img = Image.new("RGB", (image_width, image_height), "black")
    draw = ImageDraw.Draw(img)

    # Load a default font
    try:
        font = ImageFont.truetype("arial.ttf", font_size)
    except IOError:
        font = ImageFont.load_default()

    # Draw each digit in its respective box
    for i in range(num_digits):
        # Calculate the position for the digit
        digit = str(i)
        if len(digit) == 1:
            digit = '0' + digit
        text_width, text_height = draw.textsize(digit, font=font)
        x = (box_width - text_width) // 2
        y = (i * box_height) + (box_height - text_height) // 2

        # Draw the digit
        draw.text((x, y), digit, fill="white", font=font)

        # Draw the box border
        draw.rectangle(
            [(0, i * box_height), (box_width - 1, (i + 1) * box_height - 1)],
            outline="black"
        )

    # Save the image
    img.save(f'{output_path}.png')
    bitstream = image_to_bitstream(img)
    with open(f'{output_path}.mem', 'w+') as f:
        f.write(bitstream)

def generate_game_over_sprites(output_path):
    '''
    Create a single 1280x1440 sprite sheet image containing:
    1. "GAME OVER\nYOU WIN"
    2. "GAME OVER\nYOU LOSE"
    Each occupies half the height of the sprite sheet (720px each).
    '''
    # Image dimensions
    width, height = 700, 110
    sprite_sheet_height = height * 4  # Two sprites stacked vertically

    # Text and font settings
    font_size = 80
    try:
        font = ImageFont.truetype("arialbd.ttf", font_size)  # Bold Arial
    except IOError:
        font = ImageFont.load_default()

    texts = [
        "GAME OVER","YOU WIN",
        "GAME OVER","YOU LOSE"
    ]

    # Create a blank sprite sheet with a black background
    sprite_sheet = Image.new("RGB", (width, sprite_sheet_height), "black")
    draw = ImageDraw.Draw(sprite_sheet)

    for i, text in enumerate(texts):
        # Calculate vertical offset for the current sprite
        y_offset = i * height

        # Split the text into lines and calculate centering
        lines = text.split("\n")
        total_text_height = sum(draw.textbbox((0, 0), line, font=font)[3] - draw.textbbox((0, 0), line, font=font)[1] for line in lines)
        y_start = y_offset + (height - total_text_height) // 2

        # Draw each line of text centered
        y = y_start
        for line in lines:
            text_bbox = draw.textbbox((0, 0), line, font=font)
            text_width = text_bbox[2] - text_bbox[0]
            x = (width - text_width) // 2
            draw.text((x, y), line, fill="white", font=font)
            y += text_bbox[3] - text_bbox[1]

    # Save the image
    sprite_sheet.save(f'{output_path}.png')
    bitstream = image_to_bitstream(sprite_sheet)
    with open(f'{output_path}.mem', 'w+') as f:
        f.write(bitstream)
    


# Example usage
generate_digit_column("../data/digit_column")
generate_game_over_sprites("../data/game_over")
