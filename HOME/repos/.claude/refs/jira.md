# Jira Conventions

- Reference: [SRE Jira Guidelines](https://tatari.atlassian.net/wiki/spaces/SRE/pages/24772927/Jira+Guidelines)

## Issue Types

- **Epic** - large body of work encompassing multiple Stories
- **Story** - smallest unit of work with a clear end-user requirement
- **Spike** - time-boxed investigation; output is documentation and/or 0..N follow-on Stories/Spikes; can conclude "we are not going forward" but the docs must say so

## Ticket Naming (Summary)

- Capitalize the important words
- Keep it as short as possible; not sentences
- No magic strings or prefixes (use tags/labels instead)
- If the title has "investigate" or "determine" it is probably a Spike

## Acceptance Criteria

- **Required** on Stories and Epics; **optional** on Spikes (default Spike AC: time-boxed investigation producing documentation and/or follow-on work items)
- A bulleted list of assert-style statements — at the end, anyone can verify every item is true and know the work is complete
- Bulleted list, not numbered
- 3-7 items max; consolidate related checks into single assertions
- Each item is an assertable statement; need not be a full sentence; if a full sentence, no end punctuation
- Think of them as boolean checks: all must be true for the ticket to be Done

Example:
```
- Ingestion script reads from V2 report URL
- Legal name fields are no longer written to DynamoDB
- All unit tests pass with updated test data
- SM secret updated with new report URL
```

## Description

- Lead with context: why this work exists
- Include links to planning docs, PRs, Slack threads, Confluence pages
- Keep it scannable; use headers and bullets over paragraphs

## JQL Searches (Atlassian MCP)

- `searchJiraIssuesUsingJql` always carries `fields` and `maxResults`; the default field set includes `description`, which makes every row large
- `maxResults`: at most 25 (schema max is 100); page with `nextPageToken` instead of raising it
- `fields`: a small list, e.g. `["summary", "status", "assignee", "updated"]`; add `description` or `comment` only for the issue being read; never `"*all"`
- `responseContentFormat: "markdown"`
- `searchResultMode: "count"` only when a count is all that is needed
