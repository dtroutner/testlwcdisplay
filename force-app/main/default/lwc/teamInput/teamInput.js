import { LightningElement, api } from 'lwc';

export default class TeamInput extends LightningElement {
    @api value;
    typedTeam = '';
    submitted = false;

    handleInput(event) {
        this.typedTeam = event.target.value;
    }

    handleSubmit() {
        const team = (this.typedTeam || '').trim();
        const payload = { teamName: team };
        this.submitted = true;
        this.dispatchEvent(
            new CustomEvent('valuechange', { detail: { value: payload } })
        );
    }

    get isDisabled() {
        return this.submitted;
    }

    get submittedTeam() {
        return this.typedTeam && this.typedTeam.trim() ? this.typedTeam : 'Go Sports';
    }
}