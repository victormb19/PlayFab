using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Players.Domain;
using PlayFab.ClientModels;
using PlayFab.GroupsModels;
using PlayFab.Profile;
using GroupEntityKey = PlayFab.GroupsModels.EntityKey;

namespace PlayFab.Competitions
{
    /// Quién está en un grupo y cómo invitar a alguien: el creador lo hace desde su cliente, así la
    /// invitación sale a su nombre.
    internal sealed class CompetitionMembers
    {
        private const string MasterAccount = "master_player_account";

        private readonly IPlayFabGroupsApi groups;
        private readonly IPlayFabProfileApi profile;

        public CompetitionMembers(IPlayFabGroupsApi groups, IPlayFabProfileApi profile)
        {
            this.groups = groups;
            this.profile = profile;
        }

        public void List(string competitionId, Action<OperationResult<IReadOnlyList<PlayerRef>>> onDone)
        {
            groups.ListGroupMembers(new ListGroupMembersRequest { Group = MembershipAnswers.Group(competitionId) },
                response => onDone(OperationResult<IReadOnlyList<PlayerRef>>.Succeeded(Players(response))),
                error => onDone(OperationResult<IReadOnlyList<PlayerRef>>.Failed(error.ErrorMessage)));
        }

        /// El juego conoce al invitado por su id de PlayFab; Groups necesita su entidad de título.
        public void Invite(string competitionId, string playerId, Action<OperationResult> onDone)
        {
            profile.GetAccountInfo(new GetAccountInfoRequest { PlayFabId = playerId },
                account => groups.InviteToGroup(
                    new InviteToGroupRequest { Group = MembershipAnswers.Group(competitionId), Entity = TitleEntity(account) },
                    _ => onDone(OperationResult.Succeeded()), error => onDone(OperationResult.Failed(error.ErrorMessage))),
                error => onDone(OperationResult.Failed(error.ErrorMessage)));
        }

        private static GroupEntityKey TitleEntity(GetAccountInfoResult account)
        {
            var key = account.AccountInfo.TitleInfo.TitlePlayerAccount;
            return new GroupEntityKey { Id = key.Id, Type = key.Type };
        }

        private static IReadOnlyList<PlayerRef> Players(ListGroupMembersResponse response)
        {
            return (response.Members ?? new List<EntityMemberRole>())
                .SelectMany(role => role.Members ?? new List<EntityWithLineage>())
                .Select(member => new PlayerRef(member.Lineage != null && member.Lineage.TryGetValue(MasterAccount, out var master)
                    ? master.Id : member.Key.Id, string.Empty))
                .ToArray();
        }
    }
}
