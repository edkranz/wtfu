# Acceptance criteria

- A1: Each picked issue produces a PR from branch factory/issue-N that references Closes #N, and the iOS build check passes on its head commit: swift test for WTFUCore, WTFU.xcodeproj matching xcodegen 2.45.3 output, and an unsigned iOS Simulator build of the committed project with Xcode 26.2
  Owner: unassigned; status: NOT VERIFIED; evidence: none.
- A2: A factory PR merges only after an independent Claude review job returns verdict approve, all PR checks are green and the guard finds no change to protected paths or signing settings; otherwise it gets factory:needs-human after at most 2 repair attempts
  Owner: unassigned; status: NOT VERIFIED; evidence: none.
- A3: After a factory merge, an Xcode Cloud Release check run on the merge commit completes with success; a failed archive opens a factory:incident issue and pickup halts until it is closed
  Owner: unassigned; status: NOT VERIFIED; evidence: none.
