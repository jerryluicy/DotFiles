---
name: slack-daily-catchup
description: Summarizes the Slack threads where the current user was mentioned, by username or through a user group, since 5 PM Toronto time on the previous business day, scanning a chosen set of channels plus DMs. One bullet per thread, direct mentions before group mentions, each marked with whether the user has responded. Use when the user asks to catch up on Slack, asks what they missed or which mentions are waiting, or asks for a Slack daily or morning catch-up. Not for summarizing a named channel, a single thread link, or a custom date range.
---

# Slack daily catch-up

The output is a to-do list of threads waiting on the user, so it contains only threads that tag them. Channel noise, alerts and untagged discussion are left out: they are what the user is trying to skip.

## 1. Identify the user, groups and channels

- Read the current user's Slack profile (no user ID) to get their ID. Don't reuse an ID from memory or an earlier run.
- Groups and channels come from the request or the user's saved preferences. If either is missing, ask for both in one question. The connector can't list group membership, and guessing either one fills the list with other people's threads or misses theirs.
- If the user says "all channels", scan every channel they're in instead of the list. Warn that this is slow (a busy weekday can take 25+ result pages).

Why a channel list: the connector can't search for mentions (a query for `<@USER_ID>` or `@handle` is dropped and returns every message), so finding mentions means reading messages. Reading only the listed channels keeps a run to a few pages.

## 2. Work out the window

Run `python3 scripts/window.py` from this skill's folder. It prints the start (17:00 Toronto on the previous business day; the Friday before when yesterday was a weekend), the end (now), Unix timestamps, and the date for search filters. Exit code 2 means bad arguments; the error line says which.

Put the window in the output header so the user sees what was covered.

## 3. Find the mentions

1. For each listed channel, search with filter `in:#channel-name after:<search_after_date>` (add `before:` the day after the window end for a past window), `include_bots` false, newest first, `response_format` detailed. Detailed is needed because concise cuts long messages (a tag at the end gets lost) and omits `thread_ts`. Search, unlike reading the channel, also returns thread replies.
2. Search channel types `im,mpim` the same way. Every DM message in the window counts as a direct mention.
3. For "all channels", replace step 1 with one search using `only_my_channels` true.
4. Follow the cursor until a page reaches messages older than `oldest_ts`. Dedupe by channel and `ts`, since pages repeat items at their edges.
5. Scan each message's text:
   - direct: contains `<@USER_ID`
   - group: contains `<@GROUP_ID` or `<!subteam^GROUP_ID` (both forms show up)
6. Keep the user's own messages aside: they are not mentions, but step 5 uses them. Ignore bot messages except one that assigns the user something, such as an issue assignment, since that is an action item.

## 4. Group by thread

- Key each mention by its parent `thread_ts` (or its own `ts` if top-level). One bullet per thread.
- A thread with both kinds of mention is direct: the personal tag is the stronger signal.
- Read each thread from `oldest_ts` so the summary covers what was asked and anything that happened after, such as someone else already answering.

## 5. Response status

The connector does not expose Slack's read markers, so "read" can't be known. Report what can be:

- ✅ **Responded**: the user wrote in the thread after the mention (their messages from step 3 show this), or reacted to the mentioning message (check its reactions).
- 🔵 **No response**: neither happened.

Say once in the header that Slack's read markers aren't available, so the status means response, not read.

## 6. Output

```
**Slack catch-up** · Fri 17:00 → Mon 09:12 Toronto · 7 channels + DMs · status = responded or not (read markers unavailable)

**@you**
- 🔵 #channel · Author: what they need from you, and where it stands now. [link]

**@group**
- ✅ #channel · Author (@group): ...
```

- Direct mentions first because they are addressed to the user personally; group mentions often need no action.
- Within a section, 🔵 before ✅, then newest first, so open items lead.
- At most two short sentences per bullet, starting with what the user needs to do, so the list scans quickly.
- Each bullet links to its thread so the user can jump straight in.
- An empty section gets "None."; no mentions at all gets one line saying so.
- Nothing after the list; the user will ask follow-ups.
