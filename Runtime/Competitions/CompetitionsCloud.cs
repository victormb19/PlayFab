using System;
using System.Collections.Generic;
using GameBackEnd;
using GameBackEnd.Competitions.Domain;
using PlayFab.CloudScript;

namespace PlayFab.Competitions
{
    /// Lo que necesita poderes de servidor va al CloudScript del título (PlayFab/CloudScript~).
    internal sealed class CompetitionsCloud
    {
        private readonly ICloudScriptApi cloud;

        public CompetitionsCloud(ICloudScriptApi cloud)
        {
            this.cloud = cloud;
        }

        /// Apunta la competición en el índice del buscador; si falla, sólo deja de encontrarse.
        public void Register(string competitionId) =>
            CloudCall.Run(cloud, "registerCompetition", Arguments.Of("competitionId", competitionId), _ => { });

        public void Search(string text, Action<OperationResult<IReadOnlyList<CompetitionData>>> onDone) =>
            CloudCall.Run<CompetitionListDto, IReadOnlyList<CompetitionData>>(cloud, "searchCompetitions",
                Arguments.Of("text", text), found => found.ToData(), onDone);

        /// El servidor comprueba que la amistad está confirmada antes de enseñar nada.
        public void FriendCompetitions(string friendId, Action<OperationResult<IReadOnlyList<CompetitionData>>> onDone) =>
            CloudCall.Run<CompetitionListDto, IReadOnlyList<CompetitionData>>(cloud, "getFriendCompetitions",
                Arguments.Of("friendId", friendId), found => found.ToData(), onDone);

        public void Standings(string competitionId, Action<OperationResult<IReadOnlyList<StandingEntry>>> onDone) =>
            CloudCall.Run<StandingsDto, IReadOnlyList<StandingEntry>>(cloud, "getCompetitionStandings",
                Arguments.Of("competitionId", competitionId), standings => standings.ToEntries(), onDone);

        /// El servidor quita al jugador y, si era el último, borra la competición; World Championship no se abandona.
        public void Leave(string competitionId, Action<OperationResult> onDone) =>
            CloudCall.Run(cloud, "leaveCompetition", Arguments.Of("competitionId", competitionId), onDone);

        public void Rename(string competitionId, string name, Action<OperationResult> onDone) =>
            CloudCall.Run(cloud, "renameCompetition", Arguments.Of("competitionId", competitionId, "name", name), onDone);
    }
}
