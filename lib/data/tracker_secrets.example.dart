// Client ids that this build's tracker apps were given, when they are not to be in the source.
//
// Copy this file to `tracker_secrets.dart`, next to it (git ignores that name), and fill it in.
// The build needs the copy to exist, even if you leave the values empty: a tracker whose id is
// empty simply doesn't show up in the app.

/// WeTrakr: the client id of the app you were given on WeTrakr's Discord (see TrackerKeys).
const wetrakrClientId = '';

/// Reddit: the client id of VyseTV's own "installed app" (reddit.com/prefs/apps), for the
/// Reddit IPTV catalog. Empty: that catalog finds nothing.
const redditClientId = '';
