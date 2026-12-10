using System;
using PlayFab.GroupsModels;

namespace PlayFab.Competitions
{
    public sealed class PlayFabGroupsApiAdapter : IPlayFabGroupsApi
    {
        public void CreateGroup(CreateGroupRequest request, Action<CreateGroupResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.CreateGroup(request, onSuccess, onError);
        }

        public void ListMembership(ListMembershipRequest request, Action<ListMembershipResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.ListMembership(request, onSuccess, onError);
        }

        public void ListMembershipOpportunities(ListMembershipOpportunitiesRequest request, Action<ListMembershipOpportunitiesResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.ListMembershipOpportunities(request, onSuccess, onError);
        }

        public void AcceptGroupInvitation(AcceptGroupInvitationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.AcceptGroupInvitation(request, onSuccess, onError);
        }

        public void RemoveGroupInvitation(RemoveGroupInvitationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.RemoveGroupInvitation(request, onSuccess, onError);
        }

        public void ApplyToGroup(ApplyToGroupRequest request, Action<ApplyToGroupResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.ApplyToGroup(request, onSuccess, onError);
        }

        public void ListGroupApplications(ListGroupApplicationsRequest request, Action<ListGroupApplicationsResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.ListGroupApplications(request, onSuccess, onError);
        }

        public void AcceptGroupApplication(AcceptGroupApplicationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.AcceptGroupApplication(request, onSuccess, onError);
        }

        public void RemoveGroupApplication(RemoveGroupApplicationRequest request, Action<EmptyResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.RemoveGroupApplication(request, onSuccess, onError);
        }

        public void InviteToGroup(InviteToGroupRequest request, Action<InviteToGroupResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.InviteToGroup(request, onSuccess, onError);
        }

        public void ListGroupMembers(ListGroupMembersRequest request, Action<ListGroupMembersResponse> onSuccess, Action<PlayFabError> onError)
        {
            PlayFabGroupsAPI.ListGroupMembers(request, onSuccess, onError);
        }
    }
}
