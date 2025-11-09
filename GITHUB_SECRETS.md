# GitHub Secrets Configuration for CleanupMac

This document outlines the GitHub Secrets required for CI/CD pipelines related to CleanupMac. Since CleanupMac is a bash script, CI/CD focuses on linting, testing (dry-run), and potential release automation.

## Required Secrets

### For Automated Testing and Linting
- **SHELLCHECK_API_KEY**: (Optional) If using a service for advanced shellcheck analysis or reporting.
- **COVERALLS_REPO_TOKEN**: (Not applicable, as no code coverage for bash scripts).
- **GITHUB_TOKEN**: Automatically provided by GitHub Actions for repository access (e.g., commenting on PRs).

### For Release Automation
- **RELEASE_GPG_KEY**: GPG private key for signing releases (if distributing signed binaries, though script is source-only).
- **RELEASE_GPG_PASSPHRASE**: Passphrase for the GPG key.
- **HOMEBREW_TAP_TOKEN**: If publishing to a Homebrew tap for macOS package management.

### For Deployment (if applicable)
- **DOCKER_HUB_TOKEN**: If containerizing the script for testing environments.
- **AWS_ACCESS_KEY_ID** and **AWS_SECRET_ACCESS_KEY**: For uploading artifacts to S3 or similar (e.g., release binaries).
- **MACOS_NOTARIZATION_APPLE_ID**: Apple ID for notarizing macOS binaries (if building executables).
- **MACOS_NOTARIZATION_PASSWORD**: App-specific password for notarization.
- **MACOS_NOTARIZATION_TEAM_ID**: Apple Developer Team ID.

## Setup Instructions
1. Go to your GitHub repository Settings > Secrets and variables > Actions.
2. Add each secret with its value.
3. Ensure secrets are not logged or exposed in workflows.

## Usage in Workflows
Example `.github/workflows/ci.yml`:
```yaml
name: CI
on: [push, pull_request]
jobs:
  lint:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Run ShellCheck
        run: shellcheck cleanupmac.sh
  test:
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Dry Run Test
        run: ./cleanupmac.sh --preview
  release:
    if: github.ref == 'refs/heads/main'
    runs-on: macos-latest
    steps:
      - uses: actions/checkout@v4
      - name: Create Release
        run: |
          # Use secrets for signing/uploading
          echo "Release process here"
        env:
          GPG_KEY: ${{ secrets.RELEASE_GPG_KEY }}
```

## Security Notes
- Rotate secrets regularly.
- Use least-privilege principles (e.g., dedicated Apple ID for notarization).
- Never commit secrets to code; use GitHub Secrets for CI/CD.
- For local development, use environment variables or secure storage.