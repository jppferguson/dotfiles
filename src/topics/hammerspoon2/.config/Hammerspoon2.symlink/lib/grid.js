// The window grid from Hammerspoon 1's hs.grid, which version 2 does not have.
// Cells are {x, y, w, h} in grid units; grid is {columns, rows}
const clamp = (value, low, high) => Math.max(low, Math.min(value, high))

const cellFromFrame = (frame, screen, grid) => {
  const cellWidth = screen.w / grid.columns
  const cellHeight = screen.h / grid.rows
  return {
    x: Math.round((frame.x - screen.x) / cellWidth),
    y: Math.round((frame.y - screen.y) / cellHeight),
    w: Math.max(1, Math.round(frame.w / cellWidth)),
    h: Math.max(1, Math.round(frame.h / cellHeight)),
  }
}

const frameFromCell = (cell, screen, grid) => {
  const x = clamp(cell.x, 0, grid.columns - 1)
  const y = clamp(cell.y, 0, grid.rows - 1)
  const w = clamp(cell.w, 1, grid.columns - x)
  const h = clamp(cell.h, 1, grid.rows - y)
  const cellWidth = screen.w / grid.columns
  const cellHeight = screen.h / grid.rows
  return { x: screen.x + x * cellWidth, y: screen.y + y * cellHeight, w: w * cellWidth, h: h * cellHeight }
}

// Growing at the far edge moves the near edge back instead
const grow = (start, length, limit) => {
  const newStart = start + length >= limit && start > 0 ? start - 1 : start
  return [newStart, Math.min(length + 1, limit - newStart)]
}

const resizeCell = {
  thinner: cell => ({ ...cell, w: Math.max(cell.w - 1, 1) }),
  shorter: cell => ({ ...cell, h: Math.max(cell.h - 1, 1) }),
  wider: (cell, grid) => {
    const [x, w] = grow(cell.x, cell.w, grid.columns)
    return { ...cell, x, w }
  },
  taller: (cell, grid) => {
    const [y, h] = grow(cell.y, cell.h, grid.rows)
    return { ...cell, y, h }
  },
}

// Pushing against an edge shrinks the window towards it. A window one cell
// wide (or tall) that cannot shrink moves on to the screen to the right (or
// below), when nextScreen names the direction to look in
const pushCell = (cell, direction, grid) => {
  switch (direction) {
    case "left":
      return { cell: cell.x <= 0 ? resizeCell.thinner(cell) : { ...cell, x: cell.x - 1 } }
    case "up":
      return { cell: cell.y <= 0 ? resizeCell.shorter(cell) : { ...cell, y: cell.y - 1 } }
    case "right": {
      const atEdge = cell.x + cell.w >= grid.columns
      if (atEdge && cell.w === 1) return { cell: { ...cell, x: 0 }, nextScreen: "east" }
      return { cell: { ...cell, x: cell.x + 1, w: atEdge ? cell.w - 1 : cell.w } }
    }
    case "down": {
      const atEdge = cell.y + cell.h >= grid.rows
      if (atEdge && cell.h === 1) return { cell: { ...cell, y: 0 }, nextScreen: "south" }
      return { cell: { ...cell, y: cell.y + 1, h: atEdge ? cell.h - 1 : cell.h } }
    }
    default:
      throw new Error("Unknown push direction: " + direction)
  }
}

module.exports = { cellFromFrame, frameFromCell, resizeCell, pushCell }
