# Test file for CleanupMac using bats
# To run: bats test_cleanupmac.bats

# Source the script for testing functions
# Note: This assumes functions are testable in isolation

@test "calculate_space on existing dir" {
  # Mock or test with temp dir
  skip "Integration test instead"
}

# Since hard to unit test, use integration tests

@test "preview mode runs without errors" {
  run ./cleanupmac.sh --preview
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Cleanup completed" ]]
}

@test "help displays usage" {
  run ./cleanupmac.sh --help
  [ "$status" -eq 0 ]
  [[ "$output" =~ "Usage:" ]]
}

@test "invalid option exits with error" {
  run ./cleanupmac.sh --invalid
  [ "$status" -eq 1 ]
  [[ "$output" =~ "Unknown option" ]]
}