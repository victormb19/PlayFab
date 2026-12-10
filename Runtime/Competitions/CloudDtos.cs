using System;
using System.Linq;
using GameBackEnd.Competitions.Domain;
using GameBackEnd.Players.Domain;

namespace PlayFab.Competitions
{
    /// Una competición tal como la devuelve el CloudScript.
    [Serializable]
    internal sealed class CompetitionSummaryDto
    {
        public string id;
        public string name;
        public string kind;
        public string creatorId;
        public string creatorName;
        public int members;
        public int level;
        public int group;

        public CompetitionData ToData()
        {
            var parsed = Enum.TryParse(kind, out CompetitionKind competitionKind) ? competitionKind : CompetitionKind.PlayerMade;
            return new CompetitionData(id, name, parsed, creatorId, creatorName, members, new DivisionPlace(level, group));
        }
    }

    [Serializable]
    internal sealed class StandingDto
    {
        public string playerId;
        public string pilotName;
        public string teamName;
        public int[] points = new int[0];

        public StandingEntry ToEntry() => new StandingEntry(new PlayerRef(playerId, pilotName), teamName, points);
    }

    [Serializable]
    internal sealed class StandingsDto
    {
        public StandingDto[] players = new StandingDto[0];

        public StandingEntry[] ToEntries() => players.Select(one => one.ToEntry()).ToArray();
    }

    [Serializable]
    internal sealed class CompetitionListDto
    {
        public CompetitionSummaryDto[] competitions = new CompetitionSummaryDto[0];

        public CompetitionData[] ToData() => competitions.Select(one => one.ToData()).ToArray();
    }
}
