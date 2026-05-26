@JsonAccess(serializable='always' deserializable='always')
global class FavoriteTeam {
    @AuraEnabled
    global String teamName;
}