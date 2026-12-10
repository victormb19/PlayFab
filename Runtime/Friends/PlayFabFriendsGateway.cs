using System;
using System.Collections.Generic;
using System.Linq;
using GameBackEnd;
using GameBackEnd.Friends.Domain;
using GameBackEnd.Friends.Ports.Out;
using GameBackEnd.Players.Domain;
using PlayFab.ClientModels;
using PlayFab.CloudScript;

namespace PlayFab.Friends
{
    /// La lista de amigos de PlayFab, con una etiqueta por relación que pone el servidor: «confirmed»,
    /// «requestee» (el jugador se la pidió al otro) o «requester» (el otro se la pidió al jugador).
    /// Lo que toca la lista del otro va por CloudScript.
    public sealed class PlayFabFriendsGateway : IFriendsGateway
    {
        public const string Confirmed = "confirmed";
        public const string Requestee = "requestee";
        public const string Requester = "requester";

        private readonly IPlayFabFriendsApi friends;
        private readonly ICloudScriptApi cloud;

        public PlayFabFriendsGateway(IPlayFabFriendsApi friends, ICloudScriptApi cloud)
        {
            this.friends = friends;
            this.cloud = cloud;
        }

        public void List(Action<OperationResult<IReadOnlyList<FriendData>>> onDone)
        {
            friends.GetFriendsList(new GetFriendsListRequest(),
                result => onDone(OperationResult<IReadOnlyList<FriendData>>.Succeeded(Read(result.Friends))),
                error => onDone(OperationResult<IReadOnlyList<FriendData>>.Failed(error.ErrorMessage)));
        }

        public void SendRequest(string playerId, Action<OperationResult> onDone) =>
            CloudCall.Run(cloud, "sendFriendRequest", Arguments.Of("playerId", playerId), onDone);

        public void Answer(string friendId, bool accept, Action<OperationResult> onDone) =>
            CloudCall.Run(cloud, "answerFriendRequest", Arguments.Of("friendId", friendId, "accept", accept), onDone);

        public void Remove(string friendId, Action<OperationResult> onDone) =>
            CloudCall.Run(cloud, "removeFriend", Arguments.Of("friendId", friendId), onDone);

        private static IReadOnlyList<FriendData> Read(List<FriendInfo> list)
        {
            return (list ?? new List<FriendInfo>())
                .Select(friend => new FriendData(new PlayerRef(friend.FriendPlayFabId, friend.TitleDisplayName ?? friend.Username),
                    StatusOf(friend.Tags)))
                .ToArray();
        }

        /// Sin etiqueta del juego (amigos añadidos antes de las solicitudes) cuenta como confirmado.
        private static FriendStatus StatusOf(List<string> tags)
        {
            if (tags != null && tags.Contains(Requestee))
                return FriendStatus.RequestSent;
            return tags != null && tags.Contains(Requester) ? FriendStatus.RequestReceived : FriendStatus.Confirmed;
        }
    }
}
