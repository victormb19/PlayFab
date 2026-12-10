using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Players.Domain;
using PlayFab.GroupsModels;
using PlayFab.ProfilesModels;
using ProfileEntityKey = PlayFab.ProfilesModels.EntityKey;
using GroupEntityKey = PlayFab.GroupsModels.EntityKey;

namespace PlayFab.Competitions
{
    /// Quién ha pedido entrar en un grupo. El juego conoce a cada jugador por su id de PlayFab; para
    /// responder hace falta su entidad de título, que se recuerda al leer las peticiones.
    internal sealed class JoinRequestsReader
    {
        private const string MasterAccount = "master_player_account";

        private readonly IPlayFabGroupsApi groups;
        private readonly IPlayFabEntityProfilesApi profiles;
        private readonly Dictionary<string, GroupEntityKey> entities = new Dictionary<string, GroupEntityKey>();

        public JoinRequestsReader(IPlayFabGroupsApi groups, IPlayFabEntityProfilesApi profiles)
        {
            this.groups = groups;
            this.profiles = profiles;
        }

        public void Load(string competitionId, Action<OperationResult<IReadOnlyList<PlayerRef>>> onDone)
        {
            groups.ListGroupApplications(new ListGroupApplicationsRequest { Group = MembershipAnswers.Group(competitionId) },
                response => Gather.All<GroupApplication, PlayerRef>(response.Applications ?? new List<GroupApplication>(), Describe,
                    players => onDone(OperationResult<IReadOnlyList<PlayerRef>>.Succeeded(players.ToArray()))),
                error => onDone(OperationResult<IReadOnlyList<PlayerRef>>.Failed(error.ErrorMessage)));
        }

        public GroupEntityKey EntityOf(string playerId)
        {
            return entities.TryGetValue(playerId, out var entity) ? entity : new GroupEntityKey { Id = playerId, Type = "title_player_account" };
        }

        private void Describe(GroupApplication application, Action<PlayerRef> onDone)
        {
            var applicant = application.Entity;
            var playerId = applicant.Lineage != null && applicant.Lineage.TryGetValue(MasterAccount, out var master) ? master.Id : applicant.Key.Id;
            entities[playerId] = applicant.Key;
            var request = new GetEntityProfileRequest { Entity = new ProfileEntityKey { Id = applicant.Key.Id, Type = applicant.Key.Type } };

            profiles.GetProfile(request,
                response => onDone(new PlayerRef(playerId, response.Profile?.DisplayName)),
                error => onDone(new PlayerRef(playerId, string.Empty)));
        }
    }
}
