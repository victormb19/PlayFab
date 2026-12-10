using PlayFab.GroupsModels;

namespace PlayFab.Competitions
{
    public sealed class PlayFabSessionEntity : IPlayFabEntity
    {
        public EntityKey Current => new EntityKey
        {
            Id = PlayFabSettings.staticPlayer.EntityId, Type = PlayFabSettings.staticPlayer.EntityType
        };
    }
}
