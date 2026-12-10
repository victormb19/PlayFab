using System;
using GameBackEnd;
using PlayFab.GroupsModels;

namespace PlayFab.Competitions
{
    /// Las respuestas del jugador a invitaciones, hechas desde el cliente con la API de Groups.
    internal sealed class MembershipAnswers
    {
        private readonly IPlayFabGroupsApi groups;
        private readonly IPlayFabEntity entity;

        public MembershipAnswers(IPlayFabGroupsApi groups, IPlayFabEntity entity)
        {
            this.groups = groups;
            this.entity = entity;
        }

        public void AnswerInvitation(string competitionId, bool accept, Action<OperationResult> onDone)
        {
            var group = Group(competitionId);

            if (accept)
                groups.AcceptGroupInvitation(new AcceptGroupInvitationRequest { Group = group }, _ => Done(onDone), error => Failed(onDone, error));
            else
                groups.RemoveGroupInvitation(new RemoveGroupInvitationRequest { Group = group, Entity = entity.Current },
                    _ => Done(onDone), error => Failed(onDone, error));
        }

        public void AnswerJoinRequest(string competitionId, EntityKey applicant, bool accept, Action<OperationResult> onDone)
        {
            var group = Group(competitionId);

            if (accept)
                groups.AcceptGroupApplication(new AcceptGroupApplicationRequest { Group = group, Entity = applicant },
                    _ => Done(onDone), error => Failed(onDone, error));
            else
                groups.RemoveGroupApplication(new RemoveGroupApplicationRequest { Group = group, Entity = applicant },
                    _ => Done(onDone), error => Failed(onDone, error));
        }

        public void RequestToJoin(string competitionId, Action<OperationResult> onDone)
        {
            groups.ApplyToGroup(new ApplyToGroupRequest { Group = Group(competitionId) }, _ => Done(onDone), error => Failed(onDone, error));
        }

        public static EntityKey Group(string competitionId) => new EntityKey { Id = competitionId, Type = "group" };

        private static void Done(Action<OperationResult> onDone) => onDone(OperationResult.Succeeded());

        private static void Failed(Action<OperationResult> onDone, PlayFabError error) => onDone(OperationResult.Failed(error.ErrorMessage));
    }
}
