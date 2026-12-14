# Contributing to ZRuby

ZRuby only accepts pull requests from vouched contributors.  Pull requests
from anyone else are closed automatically.

## What to expect from review

Not every part of ZRuby gets the same level of review:

- **Heavily scrutinized:** the VM, the compiler, object layout, and the
  concurrency and parallelism models (green threads, the scheduler,
  Ractors).  If your change touches these, be ready to explain how it works
  and why it's the right approach, in proportion to how complex it is.
- **Lighter review:** library code, such as builtins and the `ruby/spec`
  burndown.

## AI and LLM contributions

AI and LLM assisted contributions are welcome.  However, you are the
author of the pull request, not a relay for a model.  Don't act as a proxy
that pastes model output and forwards review questions back to it.  You
should understand the change well enough to discuss it yourself.

If there's part of a change you don't understand, say so in the pull
request.  That's much better than guessing.  Keep in mind that if neither of
us understands it, I probably won't merge it.

## Getting vouched

Open an issue introducing yourself and describing what you'd like to work on.
A maintainer, or anyone who is already vouched, can vouch for you by
commenting `vouch` on your issue.  Once you're added to
[`.github/VOUCHED.td`](.github/VOUCHED.td) you can open pull requests.

If your pull request was closed before you were vouched, open a new one
once you've been vouched.

## Vouching for others

If you're vouched, you can vouch for someone else by commenting on any issue:

- `vouch` vouches for the issue author
- `vouch @user` vouches for a specific user
- `vouch @user <reason>` vouches with a note

Only vouch for people you trust to contribute in good faith.
