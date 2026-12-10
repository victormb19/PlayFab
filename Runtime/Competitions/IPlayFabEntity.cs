using PlayFab.GroupsModels;

namespace PlayFab.Competitions
{
    /// La entidad con la que ha iniciado sesión el jugador (su cuenta de título).
    public interface IPlayFabEntity
    {
        EntityKey Current { get; }
    }
}
