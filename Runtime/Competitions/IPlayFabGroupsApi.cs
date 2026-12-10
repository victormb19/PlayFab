using System;
using PlayFab.GroupsModels;

namespace PlayFab.Competitions
{
    /// Las llamadas de Groups que usa el juego, para poder sustituir la red en los tests.
    public interface IPlayFabGroupsApi
    {
        void CreateGroup(CreateGroupRequest request, Action<CreateGroupResponse> onSuccess, Action<PlayFabError> onError);
        void ListMembership(ListMembershipRequest request, Action<ListMembershipResponse> onSuccess, Action<PlayFabError> onError);
        void AcceptGroupInvitation(AcceptGroupInvitationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError);
        void RemoveGroupInvitation(RemoveGroupInvitationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError);
        void ApplyToGroup(ApplyToGroupRequest request, Action<ApplyToGroupResponse> onSuccess, Action<PlayFabError> onError);
        void ListGroupApplications(ListGroupApplicationsRequest request, Action<ListGroupApplicationsResponse> onSuccess, Action<PlayFabError> onError);
        void AcceptGroupApplication(AcceptGroupApplicationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError);
        void RemoveGroupApplication(RemoveGroupApplicationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError);
        void InviteToGroup(InviteToGroupRequest request, Action<InviteToGroupResponse> onSuccess, Action<PlayFabError> onError);
        void ListGroupMembers(ListGroupMembersRequest request, Action<ListGroupMembersResponse> onSuccess, Action<PlayFabError> onError);
        void ListMembershipOpportunities(ListMembershipOpportunitiesRequest request, Action<ListMembershipOpportunitiesResponse> onSuccess, Action<PlayFabError> onError);
    }
}
