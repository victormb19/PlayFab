using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using PlayFab.DataModels;
using DataEntityKey = PlayFab.DataModels.EntityKey;

namespace PlayFab.Competitions
{
    /// Lee el objeto «competition» de uno o varios grupos.
    internal sealed class CompetitionObjectsReader
    {
        private readonly IPlayFabDataApi data;

        public CompetitionObjectsReader(IPlayFabDataApi data)
        {
            this.data = data;
        }

        /// Un grupo sin objeto «competition» no es una competición del juego: llega como null.
        public void Read(DataEntityKey key, Action<OperationResult<CompetitionData>> onDone)
        {
            data.GetObjects(new GetObjectsRequest { Entity = key, EscapeObject = true },
                response => onDone(OperationResult<CompetitionData>.Succeeded(Parse(key.Id, response))),
                error => onDone(OperationResult<CompetitionData>.Failed(error.ErrorMessage)));
        }

        /// Pide todos a la vez y responde cuando han llegado, sin los que no son competiciones.
        public void ReadAll(IReadOnlyList<DataEntityKey> keys, Action<OperationResult<IReadOnlyList<CompetitionData>>> onDone)
        {
            Gather.All<DataEntityKey, OperationResult<CompetitionData>>(keys, Read, results => onDone(Combine(results)));
        }

        private static OperationResult<IReadOnlyList<CompetitionData>> Combine(IReadOnlyList<OperationResult<CompetitionData>> results)
        {
            var failure = results.FirstOrDefault(one => !one.Success);
            return failure != null
                ? OperationResult<IReadOnlyList<CompetitionData>>.Failed(failure.ErrorMessage)
                : OperationResult<IReadOnlyList<CompetitionData>>.Succeeded(results.Select(one => one.Value).Where(one => one != null).ToArray());
        }

        private static CompetitionData Parse(string groupId, GetObjectsResponse response)
        {
            return response.Objects != null && response.Objects.TryGetValue(CompetitionObject.Name, out var found)
                ? UnityEngine.JsonUtility.FromJson<CompetitionObject>(found.EscapedDataObject).ToData(groupId)
                : null;
        }
    }
}
