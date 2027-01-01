export const HELP_ARTICLES = [
  {
    slug: 'start-here',
    title: 'Start here',
    role: 'Everyone',
    body: [
      'Sign in, then use the left rail. My holds Teams, Tournaments, and Training. Feed and Rankings sit below that group. Help is the last item on the same rail, including the phone menu.',
      'Open a team, tournament, or training from its list. On a phone, the pages for that open item sit on the bottom bar. The profile picture opens notifications, Profile, and Sign out.',
      'Every page below a top-level page has a breadcrumb back to where you came from. A modal breadcrumb closes the modal.'
    ]
  },
  {
    slug: 'teams-create',
    title: 'Create a team',
    role: 'Director',
    body: [
      'Open Teams, choose Add, then New team. Required fields are marked with an asterisk. Saving an incomplete form lists why it cannot save.',
      'Team name, sport, age group, gender unless the sport sets it, level, rating from 50 to 100, phone, city, state or province, ZIP, home venue, season, and season year are required. Season year is this year or next year. A new season is a new team.',
      'City and home venue search with Google Places when place search is available. Choose a suggestion so the saved location is a place. Choosing a city fills the state. Home venue is one field: the chosen place is both the venue and its address. If place search is unavailable, a typed city or venue can still be saved.',
      'Creating a team does not ask for a payment amount. After save, you are the director. The new team appears on Teams and opens on Home.'
    ]
  },
  {
    slug: 'teams-join',
    title: 'Join a team by ID',
    role: 'Guardian or player',
    body: [
      'Open Teams, choose Add, then by ID. Team ID is required. Choose Guardian or Player, and enter the player first and last name when you have them.',
      'A failed request says why, including a missing Team ID or an ID that no active team uses. Staff see the request on Join requests. The team opens after they approve it.',
      'The Join a team breadcrumb returns to Teams.'
    ]
  },
  {
    slug: 'teams-open',
    title: 'Open a team',
    role: 'Everyone on the team',
    body: [
      'On Teams, click a team row to open Home. The row menu holds Copy ID, Hide, and, for staff, Mark inactive or Reactivate. Show all includes hidden and inactive teams.',
      'Home shows the profile card. See all expands city through Recent games. Next event and Recent games use dates such as Feb 2, 2027 and 12-hour times such as 3:00 PM. Team ID stays visible and less prominent. Staff can Edit the team, including the public message and the private team message.',
      'Staff tabs are Feed, Promotions, Inquiries, Followers, Join requests, and Staff. A guardian or player sees Feed and Staff.'
    ]
  },
  {
    slug: 'teams-staff',
    title: 'Add staff',
    role: 'Director or manager',
    body: [
      'On team Home, open the Staff tab. Enter the staff email and choose director, manager, or coach. Email is required. A failed invite says why.',
      'Invite shows a copyable link. TeamTango does not send that email. The invited person signs in with that email and appears on Staff with the invited role. Remove asks for confirmation, and the last director cannot be removed.',
      'A director has manager permissions plus payment setup and refunds. Managers and coaches can view payments and cannot set them up or refund.'
    ]
  },
  {
    slug: 'teams-roster',
    title: 'Roster and guardians',
    role: 'Staff, guardian, or player',
    body: [
      'Staff open Roster to add a player. First name and last name are required. At least one of player email or parent or guardian email is required. Required fields are marked, and a failed submit says why.',
      'On an expanded player, Link user can add a second guardian email. If that person already has an account, they link now. If not, copy the invite link.',
      'A guardian or player uses Invite someone, copies the invite link, and the invited person opens that page, chooses a password, and sees the team. Opening a roster row shows player information, contact info, and Message for each other linked account. Message opens that conversation. The breadcrumb returns to Roster. Remove from roster and Delete on a linked user or invite ask for confirmation.'
    ]
  },
  {
    slug: 'teams-feed',
    title: 'Team posts and promotions',
    role: 'Staff, guardian, or player',
    body: [
      'The team feed lives on Home. Staff can post to players, parents, or publicly. A coach posting only to players is hidden from guardians unless Parents is also selected.',
      'A player can post to players, parents, staff, or a combination. A guardian can post to staff, parents, or both, and never to players.',
      'A player or guardian can ask to promote a post. Staff see that request on Promotions and can make it public. An empty post cannot be submitted, and the form says why.'
    ]
  },
  {
    slug: 'teams-payments',
    title: 'Team payments',
    role: 'Director, staff, guardian, or player',
    body: [
      'The director creates payment items on Payments. Amount is a money field. Monthly payments can stay blank for pay in full, or be set to a count. A failed save says why.',
      'Each rostered player owes the usual amount unless the director sets a different amount. A guardian or linked player can Pay, and can set up a monthly plan when one is offered.',
      'Copy pay link copies the link. The raw URL is not shown. The director can refund a paid amount, and that row stays Refunded. Managers and coaches can view and cannot create items, edit amounts, or refund. Amounts stay off the public team page.',
      'A pay link opens for a linked player or guardian. A signed-in user who is not linked to that player sees You cannot open that pay link.'
    ]
  },
  {
    slug: 'teams-calendar',
    title: 'Team calendar',
    role: 'Staff, guardian, or player',
    body: [
      'Staff use + Add for Event or Availability. Event types are Game, Practice, and Other. Date, Home or Away, and duration are required on a game. Other requires a title. Opponent lookup uses the same sport and season, and can widen to all ages or all genders.',
      'Location searches with Google Places when place search is available. If place search is unavailable, a typed location can still be saved. After save, dates show as Feb 2, 2027 and times show in 12-hour form such as 3:00 PM on Calendar, event details, and team Home.',
      'Staff can edit or delete an event. Guardians and players see the change. A game outcome against a team in the system posts as unofficial until the other team posts the same result. Calendar and the public team page show Unofficial until that matching score arrives. If both teams post different scores, both calendar results stay and the result shows Disputed.'
    ]
  },
  {
    slug: 'teams-opponent',
    title: 'Claim an invited team',
    role: 'Invited contact',
    body: [
      'When a game invites a team that is not in TeamTango, staff copy the invite link. TeamTango does not send the email.',
      'The invited contact opens that link, signs in or creates an account with that email, and claims the team. Creating the account from the invite uses that email and does not wait for a confirmation email. Teams then shows the unofficial team. Create team stays blocked until Resolve teams finishes.',
      'Resolve teams can promote the unofficial team to official, or match it to an official team you already manage. Game times on that list use the same 12-hour display as Calendar.'
    ]
  },
  {
    slug: 'teams-discover',
    title: 'Teams Discover',
    role: 'Staff on an official team',
    body: [
      'Staff on an official team open Discover from the team pages. Desktop uses a comparison list. A phone uses stacked rows.',
      'Filters include age, gender, level, distance, host or travel, follow state, name, and open date. Staff can send an inquiry to the other team. That inquiry stays on Inquiries and is hidden from parents and players.',
      'A guardian or player who opens Discover is sent to Home. An unofficial team cannot use Discover.'
    ]
  }
]

export const helpArticleBySlug = (slug) => HELP_ARTICLES.find((article) => article.slug === slug) || null
