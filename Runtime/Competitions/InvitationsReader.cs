using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using PlayFab.GroupsModels;
using PlayFab.ProfilesModels;
using DataEntityKey = PlayFab.DataModels.EntityKey;
using ProfileEntityKey = PlayFab.ProfilesModels.EntityKey;

namespace PlayFab.Competitions
{
    /// Las invitaciones a grupos del jugador, con el nombre de la competición y el de quien invita.
    internal sealed class InvitationsReader
    {
        private readonly IPlayFabGroupsApi groups;
        private readonly CompetitionObjectsReader competitions;
        private readonly IPlayFabEntityProfilesApi profiles;

        public InvitationsReader(IPlayFabGroupsApi groups, CompetitionObjectsReader competitions, IPlayFabEntityProfilesApi profiles)
        {
            this.groups = groups;
            this.competitions = competitions;
            this.profiles = profiles;
        }

        public void Load(Action<OperationResult<IReadOnlyList<CompetitionInvitation>>> onDone)
        {
            groups.ListMembershipOpportunities(new ListMembershipOpportunitiesRequest(),
                response => Gather.All<GroupInvitation, OperationResult<CompetitionInvitation>>(response.Invitations ?? new List<GroupInvitation>(), Describe,
                    described => onDone(Combine(described))),
                error => onDone(OperationResult<IReadOnlyList<CompetitionInvitation>>.Failed(error.ErrorMessage)));
        }

        private void Describe(GroupInvitation invitation, Action<OperationResult<CompetitionInvitation>> onDone)
        {
            var group = new DataEntityKey { Id = invitation.Group.Id, Type = invitation.Group.Type };
            competitions.Read(group, competition =>
            {
                if (!competition.Success || competition.Value == null)
                    onDone(OperationResult<CompetitionInvitation>.Succeeded(null));
                else
                    AddInviter(invitation, competition.Value, onDone);
            });
        }

        /// Sin perfil legible, la invitación sale sin nombre de quien invita.
        private void AddInviter(GroupInvitation invitation, CompetitionData competition,
            Action<OperationResult<CompetitionInvitation>> onDone)
        {
            var inviter = invitation.InvitedByEntity.Key;
            var request = new GetEntityProfileRequest { Entity = new ProfileEntityKey { Id = inviter.Id, Type = inviter.Type } };

            profiles.GetProfile(request,
                response => onDone(Invitation(competition, response.Profile?.DisplayName)),
                error => onDone(Invitation(competition, string.Empty)));
        }

        private static OperationResult<CompetitionInvitation> Invitation(CompetitionData competition, string inviterName)
        {
            return OperationResult<CompetitionInvitation>.Succeeded(
                new CompetitionInvitation(competition.Id, competition.Name, inviterName));
        }

        /// Un grupo que no es competición del juego o que no se puede leer no sale en los avisos.
        private static OperationResult<IReadOnlyList<CompetitionInvitation>> Combine(IReadOnlyList<OperationResult<CompetitionInvitation>> described)
        {
            var invitations = described.Where(one => one.Value != null).Select(one => one.Value).ToArray();
            return OperationResult<IReadOnlyList<CompetitionInvitation>>.Succeeded(invitations);
        }
    }
}
