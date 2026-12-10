using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using GameBackEnd.Competitions.Ports.Out;
using GameBackEnd.Players.Domain;
using PlayFab.CloudScript;
using PlayFab.GroupsModels;
using PlayFab.Profile;
using DataEntityKey = PlayFab.DataModels.EntityKey;

namespace PlayFab.Competitions
{
    /// Cada competición es un grupo de entidades; su nombre y su creador van en el objeto «competition».
    /// Lo que el jugador puede hacer con su cuenta va por Groups; lo demás, por CloudScript.
    public sealed class PlayFabCompetitionsGateway : ICompetitionsGateway
    {
        private readonly IPlayFabGroupsApi groups;
        private readonly CompetitionCreator creator;
        private readonly CompetitionObjectsReader competitions;
        private readonly InvitationsReader invitations;
        private readonly MembershipAnswers answers;
        private readonly JoinRequestsReader joinRequests;
        private readonly CompetitionMembers members;
        private readonly CompetitionsCloud cloud;

        public PlayFabCompetitionsGateway(IPlayFabGroupsApi groups, IPlayFabDataApi data, IPlayFabEntityProfilesApi profiles,
            IPlayFabEntity entity, ICloudScriptApi cloudScript, IPlayFabProfileApi profile)
        {
            this.groups = groups;
            creator = new CompetitionCreator(groups, data);
            competitions = new CompetitionObjectsReader(data);
            invitations = new InvitationsReader(groups, competitions, profiles);
            answers = new MembershipAnswers(groups, entity);
            joinRequests = new JoinRequestsReader(groups, profiles);
            members = new CompetitionMembers(groups, profile);
            cloud = new CompetitionsCloud(cloudScript);
        }

        public void ListMine(Action<OperationResult<IReadOnlyList<CompetitionData>>> onDone) =>
            Guard.Run(onDone, () => groups.ListMembership(new ListMembershipRequest(),
                response => competitions.ReadAll(Groups(response), onDone),
                error => onDone(OperationResult<IReadOnlyList<CompetitionData>>.Failed(error.ErrorMessage))));

        public void Create(string name, string creatorId, Action<OperationResult<CompetitionData>> onDone) =>
            Guard.Run(onDone, () => creator.Create(name, creatorId, created =>
            {
                if (created.Success)
                    cloud.Register(created.Value.Id);
                onDone(created);
            }));

        public void LoadInvitations(Action<OperationResult<IReadOnlyList<CompetitionInvitation>>> onDone) =>
            Guard.Run(onDone, () => invitations.Load(onDone));

        public void AnswerInvitation(string competitionId, bool accept, Action<OperationResult> onDone) =>
            Guard.Run(onDone, () => answers.AnswerInvitation(competitionId, accept, onDone));

        public void ListJoinRequests(string competitionId, Action<OperationResult<IReadOnlyList<PlayerRef>>> onDone) =>
            Guard.Run(onDone, () => joinRequests.Load(competitionId, onDone));

        public void AnswerJoinRequest(string competitionId, string playerId, bool accept, Action<OperationResult> onDone) =>
            Guard.Run(onDone, () => answers.AnswerJoinRequest(competitionId, joinRequests.EntityOf(playerId), accept, onDone));

        public void Search(string text, Action<OperationResult<IReadOnlyList<CompetitionData>>> onDone) =>
            Guard.Run(onDone, () => cloud.Search(text, onDone));

        public void RequestToJoin(string competitionId, Action<OperationResult> onDone) =>
            Guard.Run(onDone, () => answers.RequestToJoin(competitionId, onDone));

        public void LoadStandings(string competitionId, Action<OperationResult<IReadOnlyList<StandingEntry>>> onDone) =>
            Guard.Run(onDone, () => cloud.Standings(competitionId, onDone));

        public void ListMembers(string competitionId, Action<OperationResult<IReadOnlyList<PlayerRef>>> onDone) =>
            Guard.Run(onDone, () => members.List(competitionId, onDone));

        public void Invite(string competitionId, string playerId, Action<OperationResult> onDone) =>
            Guard.Run(onDone, () => members.Invite(competitionId, playerId, onDone));

        public void Leave(string competitionId, Action<OperationResult> onDone) => Guard.Run(onDone, () => cloud.Leave(competitionId, onDone));

        public void Rename(string competitionId, string name, Action<OperationResult> onDone) =>
            Guard.Run(onDone, () => cloud.Rename(competitionId, name, onDone));

        public void ListFriendCompetitions(string friendId, Action<OperationResult<IReadOnlyList<CompetitionData>>> onDone) =>
            Guard.Run(onDone, () => cloud.FriendCompetitions(friendId, onDone));

        private static IReadOnlyList<DataEntityKey> Groups(ListMembershipResponse response) =>
            (response.Groups ?? new List<GroupWithRoles>()).Select(one => new DataEntityKey { Id = one.Group.Id, Type = one.Group.Type }).ToArray();
    }
}
