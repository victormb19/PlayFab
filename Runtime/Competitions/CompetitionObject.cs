using System;
using GameBackEnd.Competitions.Domain;
using UnityEngine;

namespace PlayFab.Competitions
{
    /// El objeto de entidad «competition» de cada grupo, guardado como JSON.
    [Serializable]
    internal sealed class CompetitionObject
    {
        public const string Name = "competition";

        public string name;
        public string kind;
        public string creatorId;

        public static string ToJson(string competitionName, string creatorId)
        {
            return JsonUtility.ToJson(new CompetitionObject
            {
                name = competitionName, kind = CompetitionKind.PlayerMade.ToString(), creatorId = creatorId
            });
        }

        public CompetitionData ToData(string groupId)
        {
            var parsed = Enum.TryParse(kind, out CompetitionKind competitionKind) ? competitionKind : CompetitionKind.PlayerMade;
            return new CompetitionData(groupId, name, parsed, creatorId, string.Empty, 0);
        }
    }
}
