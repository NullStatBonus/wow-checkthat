# Tasks

- [x] 1.1 Read path lists with `-z` (#455); verify with a test of non-ASCII paths in `changed`, `added_or_modified`, `active_changes` and `addon_since_tag`
- [x] 1.2 Keep skip-worktree and intent-to-add on the temporary index (#456); verify with tests for a skip-worktree file with a local edit and an intent-to-add file
- [x] 1.3 Report `tightened` schemas (#457); verify with tests for true or absent to false or a schema, and for opening a closed schema
- [x] 1.4 Break each fix once and see its test fail; restore it and see the tests pass
