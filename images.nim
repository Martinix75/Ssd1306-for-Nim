#[
  images.nim - Bitmap images for the Nim framebuffer (ssd1306 library)
  --------------------------------------------------------------------
  Description : Monochrome images stored column by column, plus makeImg() to
                define your own images (also in your own program).
  Target      : any (pure Nim)
  Version     : 1.0.0
  Tested      : RP2040 + SSD1306 128x64 (I2C), Nim 2.2.x
  Author      : Martin Andrea (Martinix75)
  Repository  : https://github.com/Martinix75/Raspberry_Pico/tree/main/Libs/ssd1306

  The MIT License (MIT)
  Copyright (c) 2022-2026 Martin Andrea (Martinix75)

  Permission is hereby granted, free of charge, to any person obtaining a copy
  of this software and associated documentation files (the "Software"), to deal
  in the Software without restriction, including without limitation the rights
  to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
  copies of the Software, and to permit persons to whom the Software is
  furnished to do so, subject to the following conditions:

  The above copyright notice and this permission notice shall be included in
  all copies or substantial portions of the Software.

  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
  IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
  LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
  OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
  SOFTWARE.
]#

## Bitmap images.
##
## An image is a list of COLUMNS, from left to right: one number per column.
## In every number bit 0 is the TOP pixel, bit 1 the one below, and so on.
## Maximum height: 32 rows. Width: any number of columns.
##
## Example: a 5x5 arrow pointing up
##
## ::
##
##   column:  0  1  2  3  4
##   bit 0    .  .  #  .  .
##   bit 1    .  #  #  #  .
##   bit 2    #  .  #  .  #
##   bit 3    .  .  #  .  .
##   bit 4    .  .  #  .  .
##
##   column 0 = bit 2      = 0x04
##   column 1 = bit 1      = 0x02
##   column 2 = bits 0..4  = 0x1F
##   column 3 = 0x02, column 4 = 0x04
##
##   const arrow = makeImg([0x04'u, 0x02, 0x1F, 0x02, 0x04], rows = 5)
##   d.image(10, 10, 1, img = arrow)

type
  ImageDisplay* = object
    byteImg*: seq[uint]          ## one value per column, bit 0 = top pixel
    xSizeImg*, ySizeImg*: int    ## width (columns) and height (rows)

proc makeImg*(columns: openArray[uint]; rows: int): ImageDisplay =
  ## Build an image from its columns (bit 0 = top pixel); *rows* = height (1..32).
  ## Use it in a `const`: the image is prepared at compile time, and a wrong
  ## height stops the compilation with a clear message.
  doAssert rows in 1..32, "makeImg: the height must be between 1 and 32 rows"
  result = ImageDisplay(byteImg: @columns, xSizeImg: columns.len, ySizeImg: rows)

const
  img1 = makeImg([0x7FFF'u, 0x7FF8, 0x7FC0, 0x7E00, 0x7E00, 0x7E00, 0x43E0, 0x77FE,
                  0x6FFE, 0x43E0, 0x7E00, 0x7E00, 0x7E00, 0x7FC0, 0x7FF8, 0x7FFF], rows = 16)
  iom1 = makeImg([0x7FE7'u, 0xFFF7, 0x7FE7, 0x0, 0x0, 0x3C0, 0xFF0, 0x1FF8, 0x3C3C, 0x781E,
                  0x700E, 0xE007, 0xE007, 0x700E, 0x380E, 0x3C3C, 0x1FF8, 0xFF0, 0x3C0, 0x0,
                  0x0, 0x7FFE, 0xFFFF, 0x7FFE, 0x0, 0x0, 0x3FE, 0x7FF, 0x3FE, 0x0, 0x0,
                  0x7FFE, 0xFFFF, 0x7FFE], rows = 16)

proc initImg*(nameImg = "img1"): ImageDisplay =
  ## Returns an image of the library by name ("img1", "iom1").
  ## Unknown names return an empty image (nothing is drawn) and print a message.
  case nameImg
  of "img1": result = img1
  of "iom1": result = iom1
  else:
    echo "initImg: unknown image: ", nameImg
    result = ImageDisplay()
