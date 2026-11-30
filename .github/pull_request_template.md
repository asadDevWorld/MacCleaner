**What this changes**

**Safety check**
- [ ] `swift test` passes
- [ ] Nothing new can delete or move a user's own files (Desktop, Documents, Downloads, Pictures, Movies, Music, iCloud)
- [ ] New cleanup items only point at data that rebuilds itself
- [ ] I tried it in the built app (`./scripts/build-app.sh`)
