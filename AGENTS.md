# Release storage

After building and verifying each Agent MD release, commit the source and
outputs/AgentMD.dmg, tag the release with its version, and push the commit
and tag to the private GitHub repository configured as origin.
Add short change bullets to `ReleaseNotes/v<version>.md` before tagging.
GitHub publishes them with the installer and Agent MD shows them in its update dialog.

GitHub is the source for the private Keybase mirror. Run
`bash scripts/sync-keybase.sh` from the checkout after a release. The script
reads GitHub main and tags, converts the history to SHA-1, and verifies the
Keybase refs after the push. Configure the destination with the local
`agentmd.keybaseRemote` Git setting. Commit and tag IDs can differ across
the two repositories because their Git object formats differ.
