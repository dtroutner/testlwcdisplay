import { LightningElement, api } from 'lwc';

export default class TeamDisplay extends LightningElement {
    @api value;

    get displayTeam() {
        const data = this.value?.team || this.value || {};
        const team = data.teamName;
        return team && team.trim() ? team : 'Go Sports';
    }
}