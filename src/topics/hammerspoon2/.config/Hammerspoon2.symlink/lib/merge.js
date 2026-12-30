const isPlainObject = value => value !== null && typeof value === "object" && Object.getPrototypeOf(value) === Object.prototype

// Deep merge into target. Arrays are replaced rather than merged, so a
// machine's config can shorten a list as well as extend it
const mergeInto = (target, overrides) => {
  for (const [key, value] of Object.entries(overrides)) {
    if (isPlainObject(value) && isPlainObject(target[key])) mergeInto(target[key], value)
    else target[key] = value
  }
  return target
}

module.exports = { mergeInto }
