export const HELP_ARTICLES = [
  {
    slug: 'start-here',
    title: 'Start here',
    role: 'Everyone',
    body: [
      'Sign in, then use the left rail. My holds Teams, Tournaments, and Training. Feed and Rankings sit below that group. Help is the last item on the same rail, including the phone menu.',
      'Open a team or tournament from its list. Training is one page: your own trainings, trainers you follow, and search. On a phone, the pages for an open team, tournament, or training sit on the bottom bar. The profile picture opens notifications, Profile, and Sign out.',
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
  },
  {
    slug: 'tournaments-director',
    title: 'Tournaments for a director',
    role: 'Tournament director',
    body: [
      'Open Tournaments, choose Add, and save the tournament. Required fields are marked. A failed save lists why, including a missing gender, age group, skill level, or date. City and venue search with Google Places when place search is available. A saved city or venue is not an error. Choosing a city fills the state. Venue is one Places field. If place search is unavailable, a typed city or venue can still be saved. Calendar location also searches with Google Places.',
      'Deposit, full amount, and the date the full amount is due sit on create and edit. Amounts are money fields. A team pays the deposit first, then the rest by that date. You can set a different deposit or full amount for one team, including free.',
      'On Home, staff tabs are Feed, Inquiries, Teams, and Staff. Register teams by age group, then create named divisions such as Blue and Red. Registering posts a public message, and the registered team follows the tournament. Invite staff with a copyable link. TeamTango does not send that email. Remove asks for confirmation, and the last director cannot be removed.',
      'Discover lists teams that match the tournament ages and levels, with available teams first. Calendar + Add creates a game, practice, or other event. The team dropdown shows the division. Record the official score and points there. Standings stay read-only.',
      'On Payments you can view every team card, edit a team amount, copy a pay link, and refund. You can Pay only for a team you also direct or manage. Pay all in full cannot skip an unpaid deposit. Stripe setup lives on Profile.'
    ]
  },
  {
    slug: 'tournaments-staff',
    title: 'Tournaments for tournament staff',
    role: 'Tournament staff',
    body: [
      'Open the tournament from Tournaments. Home shows Feed, Inquiries, Teams, and Staff. You can post publicly, send a private post to registered teams, reply to inquiries, register teams, create divisions, and add staff.',
      'Calendar + Add creates games and other events. Record the official score. Standings update from that score. Discover lists matching teams. A phone uses the bottom bar for Home, Standings, Calendar, Discover, and Payments.',
      'Payments are view only. You can see each team card. You cannot Pay, copy a pay link, edit amounts, or refund. Guardians and players do not see Payments.'
    ]
  },
  {
    slug: 'tournaments-team-staff',
    title: 'Tournaments for a team director or manager',
    role: 'Team director or manager',
    body: [
      'When your team is registered, the tournament appears on Tournaments. Open it for Home, Standings, Calendar, and Payments. Home shows the public feed and a private thread with tournament staff. Deposit, full amount, and the due date show on Home for team staff.',
      'Calendar shows tournament games copied onto the team calendar as well. A team cannot reschedule a tournament game. Standings are read-only.',
      'On Payments you see your team card. Pay or Pay all in full is available to the team director or a manager. The balance stays locked until the deposit is paid. Copy pay link copies the link and does not show the raw URL. Pay all in full sets each included due to 0.'
    ]
  },
  {
    slug: 'tournaments-coach',
    title: 'Tournaments for a coach',
    role: 'Coach',
    body: [
      'A coach of a registered team can open that tournament from Tournaments. Home, Standings, and Calendar work the same as for other team staff. Discover stays with tournament staff.',
      'Payments shows that team card. A coach can view the amounts and Copy pay link. Pay and Pay all in full stay with the team director or a manager. A coach cannot edit amounts or refund.'
    ]
  },
  {
    slug: 'tournaments-guardian',
    title: 'Tournaments for a guardian',
    role: 'Guardian',
    body: [
      'A guardian of a registered team can open the tournament from Tournaments. Home shows the public card and the public feed. Deposit, full amount, and the due date stay hidden. Standings and Calendar stay available.',
      'There is no Payments item on the tournament pages. Opening Payments returns to Home. A tournament pay link says You cannot open that pay link. Team roster payments stay on the team.'
    ]
  },
  {
    slug: 'tournaments-player',
    title: 'Tournaments for a player',
    role: 'Player',
    body: [
      'A player on a registered team can open the tournament from Tournaments. Home shows the public card and public posts. Payment amounts stay hidden.',
      'Standings and Calendar show the tournament schedule and official results. Payments is not on the tournament pages. A pay link says You cannot open that pay link.'
    ]
  },
  {
    slug: 'training-home',
    title: 'Training home',
    role: 'Everyone',
    body: [
      'Training is one page. Search sits under the intro and replaces the separate Add and Search buttons. Create starts a training you will head.',
      'A head trainer sees their own training cards above the trainers they follow. Followed trainers pin above trainings a family is on. A family reaches a training to attend by searching or by opening a followed trainer.',
      'Show all, as part of search, lists the top 100 trainers for the chosen location, closest first, then most follows. Location uses the Profile home chosen with Google Places, the same rule as training Discover. If none is set, Training asks for a location. Until Profile is set, a linked team city is used.',
      'Only a head trainer creates, edits, and deletes events. A player does not need to be on a team to register. Places rules stay the same on Profile, events, and this search.'
    ]
  },
  {
    slug: 'training-head',
    title: 'Training for a head trainer',
    role: 'Head trainer',
    body: [
      'Open Training. Search sits under the intro, above the cards. Your own training cards stay above any trainers you follow. Choose Create to start a training you will head, including when you already head another training. Training name and sport are required. Required fields are marked, and a failed save says why. You are the head trainer. Only a head trainer edits the training, invites staff, and creates, edits, or deletes events. Search finds trainers by name. Show all lists the top 100 trainers for your location, closest first, then most follows. Location uses the Profile home chosen with Google Places. If none is set, Training asks for one. Until Profile is set, a linked team city is used.',
      'On Calendar, + Add creates an event. Date, location, at least one age, gender, skill range, max players, and at least one trainer are required. Cost is a money field. An event can select more than one age, and Discover matches any age on the event. Location searches with Google Places when place search is available. A saved place is not an error. If place search is unavailable, typed text still saves. After save, dates show as Feb 2, 2027 and times show in 12-hour form such as 3:00 PM. Edit and Delete sit in the event card three-dot menu.',
      'Roster lists every player on the training, including a player who is not on a team. Add a player with first and last name. Trainers can roster players and register from the wait list. Staff can register a player over the event max. Removing a player from the master roster keeps upcoming registered and wait-listed spots until each event signup is cancelled.',
      'On Payments you see one card per player, one line per training session, with a total. Edit opens a modal. You can refund a paid session. Stripe setup lives on Profile. A family is charged only for a confirmed spot.'
    ]
  },
  {
    slug: 'training-trainer',
    title: 'Training for a trainer',
    role: 'Trainer',
    body: [
      'Open the training from Training. Trainings you staff sit with the trainings you are on. Home shows Feed, Wait list, Followers, and Staff. You cannot edit the training, invite staff, or add, edit, or delete events. Calendar event cards show Open so you can register a rostered player. Search and Show all on Training find other trainers. Create starts a training you will head.',
      'Roster lets you add a player who is not on a team. Wait list lets you register a wait-listed player, including over the event max. Removing a player from the master roster keeps upcoming spots until each event signup is cancelled.',
      'Payments are view only. You can see each player card. You cannot edit amounts or refund.'
    ]
  },
  {
    slug: 'training-guardian',
    title: 'Training for a guardian',
    role: 'Guardian',
    body: [
      'Training is one page. Search and Show all find trainers for your location, closest first, then most follows. Show all lists at most 100 trainers. Choose a home location with Google Places if Profile has none. Until Profile is set, a linked team city is used. Follow a trainer to pin that trainer at the top of Training. Open a followed or searched trainer, then open a training to attend. A player does not need to be on a team to register. After a training is open, Discover matches any age on the event.',
      'Register a linked player, including a player who is not on any team. If the event is full, registering joins the wait list and is not charged. A confirmed paid spot can be paid after you register. Unfollow keeps upcoming registered and wait-listed spots until each event signup is cancelled.',
      'Home shows Feed and Registrations. Calendar shows events your players are registered or wait-listed for. Payments shows one card per player with Copy link. Pay all in full sets each included due to 0. Families pay confirmed spots only.'
    ]
  },
  {
    slug: 'training-player',
    title: 'Training for a player',
    role: 'Player',
    body: [
      'A player account uses Training to search for a trainer, follow a trainer, and open a training to attend. Show all lists at most 100 trainers for the chosen location, closest first, then most follows. Register a linked player, including a player who is not on a team. A full event joins the wait list.',
      'Home shows Feed and Registrations. Calendar shows your registered or wait-listed events. Payments shows your card with Copy link. A wait-list signup is not charged.'
    ]
  },
  {
    slug: 'feed',
    title: 'Feed',
    role: 'Everyone signed in',
    body: [
      'Open Feed from the left rail. Feed shows public posts, scores, and availability from teams, tournaments, and trainings you follow, including your own assignments. Feed cannot create posts. Posting happens on the team, tournament, or training Home.',
      'Private team, tournament, and training posts stay off Feed. Following lists the teams, tournaments, and trainings you follow. A new public item can show a badge on Feed until you open the page.',
      'Posts start collapsed. Comment expands comments and the add-comment box. Reactions are thumbs up, thumbs down, and heart. Edit, unpublish, and delete sit under the three-dot menu when you can change that post. A team name in a post opens a popout with the team avatar, follower count, rating, and View.',
      'Feed loads the newest 50 items. Load older posts for earlier items, and Refresh for newer ones. A signed-out visit to Feed goes to sign in.'
    ]
  },
  {
    slug: 'rankings',
    title: 'Rankings',
    role: 'Everyone',
    body: [
      'Signed-out Rankings is the public page at /. Signed-in Rankings is Rankings on the left rail, including the phone menu. Both pages show the same rank. Rankings is a searchable browse. There is no own-team block and no team switcher.',
      'Choose a sport first. A signed-in choice is saved as your default. Each age and gender group is a card with its team count. Boys and co-ed groups are labeled by age only. Girls groups name the gender. Co-ed teams rank with boys. There are no age, gender, or level filters. Search finds teams across the chosen sport, including from an open group. Unofficial teams stay out. Teams are ranked by rating, then follower count.',
      'Open a group to see up to 100 compact team cards with Follow. A signed-in user can follow a team they do not already belong to. A signed-out Follow asks you to sign in. The team avatar or name opens the public team modal, with game schedule and outcomes, Availability, Follow, team information, rank, follower count, and the public message. Dates use a month name, and a shown time uses a 12-hour clock. The modal breadcrumb, Close, and the backdrop close it.',
      'A team page shows that team’s rank and follower count. On team Home those lines sit under See all.'
    ]
  },
  {
    slug: 'profile-stripe',
    title: 'Profile and Stripe',
    role: 'Everyone signed in',
    body: [
      'Open the profile picture, then Profile. The breadcrumb returns to the page that opened Profile. First name and last name are required. Required fields are marked, and a failed save says why. A profile picture is optional and must be a JPEG, PNG, GIF, or WebP image under 5 MB. People on TeamTango see your name and photo, not your email.',
      'Home location searches with Google Places. Choose a suggestion so Discover can sort trainings by distance. If place search is unavailable, typed text still saves. Until Profile has a home location, a linked team city is used.',
      'Stripe lives once on Profile and is shared by every team, tournament, and training you direct or head. Before you connect, choose the country. The choice defaults to the United States. Connect Stripe, finish onboarding, and paid checkout stays off until that account can accept charges. Appearance switches light mode and dark mode. Sign out asks you to confirm.',
      'Sign in, create an account, confirm the newest email, or reset a password from the sign-in page. Required fields are marked. A failed submit says why, including a missing email, a password that is too short, or passwords that do not match. An invite link asks for a password, then joins the player or claims the team.'
    ]
  }
]

export const helpArticleBySlug = (slug) => HELP_ARTICLES.find((article) => article.slug === slug) || null
