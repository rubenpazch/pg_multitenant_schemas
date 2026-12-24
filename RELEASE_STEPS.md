# Releasing

Publishing is automatic: pushing a `vX.Y.Z` tag runs `.github/workflows/release.yml`,
which tests, publishes to RubyGems and creates the GitHub release. It uses
[Trusted Publishing](https://guides.rubygems.org/trusted-publishing/): there is no API key.

## Every release

1. In a pull request: bump `lib/pg_multitenant_schemas/version.rb`, run `bundle install`
   (updates `Gemfile.lock`) and move `[Unreleased]` in `CHANGELOG.md` to the new version.
2. Merge it. **Merging does not publish.**
3. Tag `main`:

   ```bash
   git switch main && git pull
   git tag vX.Y.Z && git push origin vX.Y.Z
   ```

The workflow stops if the tag is not on `main` or does not match the version.

## Once, on RubyGems.org

Gem page → *Trusted publishers* → *Create* → GitHub Actions:

| Field | Value |
| --- | --- |
| Repository owner | `rubenpazch` |
| Repository name | `pg_multitenant_schemas` |
| Workflow filename | `release.yml` |
| Environment | `release` |

After the first release that way, delete the `RUBYGEMS_API_KEY` secret from the
repository and revoke that key on RubyGems.org.
