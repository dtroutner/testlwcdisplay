global with sharing class PickTeamAction {

    @InvocableMethod(
        label='Pick Favorite Team'
        description='Renders the teamInput LWC inline so the user can type their favorite team. Tests the CLT editor path in MIAW. The action runs after the user submits via the LWC.'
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
        @InvocableVariable(label='Team' description='User-supplied favorite team. Collected via the teamInput LWC rendered inline by the CLT editor.')
        global FavoriteTeam team;
    }

    @JsonAccess(serializable='always' deserializable='always')
    global class Response {
        @InvocableVariable(label='Team')
        global FavoriteTeam team;
    }
}