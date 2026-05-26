global with sharing class DisplayTeamAction {

    @InvocableMethod(
        label='Display Favorite Team'
        description='Renders the teamDisplay LWC inline showing the user-provided team name. Defaults to "Go Sports" when no team is provided. Tests the CLT renderer path in MIAW.'
    )
    global static List<Response> run(List<Request> requests) {
        List<Response> responses = new List<Response>();
        for (Request req : requests) {
            Response r = new Response();
            FavoriteTeam result = (req.team != null) ? req.team : new FavoriteTeam();
            if (String.isBlank(result.teamName)) {
                result.teamName = 'Go Sports';
            }
            r.team = result;
            responses.add(r);
        }
        return responses;
    }

    @JsonAccess(serializable='always' deserializable='always')
    global class Request {
        @InvocableVariable(label='Team' description='Optional favorite team supplied by the agent. If blank, defaults to "Go Sports".')
        global FavoriteTeam team;
    }

    @JsonAccess(serializable='always' deserializable='always')
    global class Response {
        @InvocableVariable(label='Team' description='The team to render. The renderer LWC binds to this value via the c__FavoriteTeam source type.')
        global FavoriteTeam team;
    }
}