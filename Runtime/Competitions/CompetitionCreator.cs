using System;
using System.Collections.Generic;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using PlayFab.DataModels;
using PlayFab.GroupsModels;
using DataEntityKey = PlayFab.DataModels.EntityKey;

namespace PlayFab.Competitions
{
    /// Crea el grupo y le guarda el objeto «competition» con el nombre visible y el creador.
    internal sealed class CompetitionCreator
    {
        private readonly IPlayFabGroupsApi groups;
        private readonly IPlayFabDataApi data;

        public CompetitionCreator(IPlayFabGroupsApi groups, IPlayFabDataApi data)
        {
            this.groups = groups;
            this.data = data;
        }

        /// El nombre del grupo debe ser único en PlayFab: el visible va aparte y puede repetirse.
        public void Create(string name, string creatorId, Action<OperationResult<CompetitionData>> onDone)
        {
            var request = new CreateGroupRequest { GroupName = Guid.NewGuid().ToString("N") };

            groups.CreateGroup(request,
                response => Describe(response.Group.Id, response.Group.Type, name, creatorId, onDone),
                error => onDone(OperationResult<CompetitionData>.Failed(error.ErrorMessage)));
        }

        private void Describe(string groupId, string groupType, string name, string creatorId,
            Action<OperationResult<CompetitionData>> onDone)
        {
            var description = new SetObject { ObjectName = CompetitionObject.Name, EscapedDataObject = CompetitionObject.ToJson(name, creatorId) };
            var request = new SetObjectsRequest { Entity = new DataEntityKey { Id = groupId, Type = groupType }, Objects = new List<SetObject> { description } };
            var created = new CompetitionData(groupId, name, CompetitionKind.PlayerMade, creatorId, string.Empty, 1);

            data.SetObjects(request,
                _ => onDone(OperationResult<CompetitionData>.Succeeded(created)),
                error => onDone(OperationResult<CompetitionData>.Failed(error.ErrorMessage)));
        }
    }
}
