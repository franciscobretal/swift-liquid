/// What a variable path has reached so far: a value, or a loop object read field by field.
enum Reached {
    case value(LiquidValue)
    case loop(Int)
}
