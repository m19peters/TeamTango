# TeamTango agent instructions

## Breadcrumbs

Breadcrumbs are required across the site. Every page below a top-level page and every modal must have a breadcrumb link back to where the user came from.

Use the shared `src/components/Breadcrumbs.vue` component added in PR #54.

- Pass the trail in `parents`, ordered from the top-level page to the nearest parent, and the current page or modal name in `current`. Each parent is `{ label, to?, onClick? }`.
- The nearest parent is the link back. In a modal, that link closes the modal and returns to the page or modal that opened it.
- When a modal opens from another modal, include the earlier pages and modals in the trail. Clicking an earlier link closes every modal above it.
- `src/composables/usePageBreadcrumbs.js` provides the shared page labels and trails for Teams, Tournaments, Training, and the open team or tournament.
