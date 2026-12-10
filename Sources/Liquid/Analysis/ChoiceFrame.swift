/// Code of which one branch, several or none may run, as analysis goes through it: the state before it, and what
/// every branch finished so far certainly set.
struct ChoiceFrame {
    let before: AssignmentState
    var common: AssignmentState?
}
