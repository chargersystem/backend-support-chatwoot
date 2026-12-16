<script setup>
import { useAccount } from 'dashboard/composables/useAccount';
import { messageStamp } from 'shared/helpers/timeHelper';
import CsatEmptyState from './CsatEmptyState.vue';
import CsatTableLoader from './CsatTableLoader.vue';

defineProps({
  reports: {
    type: Array,
    required: true,
  },
  isLoading: {
    type: Boolean,
    default: false,
  },
  hasFailed: {
    type: Boolean,
    default: false,
  },
});

const COLUMNS = [
  'DATE',
  'STATION',
  'CONNECTOR',
  'TYPE',
  'PROBLEM',
  'SOURCE',
  'CONTACT',
  'CONVERSATION',
];

const { accountScopedRoute } = useAccount();

const conversationRoute = conversationId =>
  accountScopedRoute('inbox_conversation', { conversation_id: conversationId });
</script>

<template>
  <div
    class="shadow outline-1 outline outline-n-container rounded-xl bg-n-solid-2 overflow-hidden"
  >
    <CsatTableLoader v-if="isLoading" />
    <CsatEmptyState
      v-else-if="hasFailed"
      icon="i-lucide-triangle-alert"
      :title="$t('STATION_REPORTS.LOAD_FAILED')"
      :description="$t('STATION_REPORTS.LOAD_FAILED_DESCRIPTION')"
    />
    <CsatEmptyState
      v-else-if="!reports.length"
      icon="i-lucide-wrench"
      :title="$t('STATION_REPORTS.NO_RECORDS')"
      :description="$t('STATION_REPORTS.NO_RECORDS_DESCRIPTION')"
    />
    <div v-else class="overflow-x-auto">
      <table class="w-full">
        <thead class="border-b border-n-container">
          <tr>
            <th
              v-for="column in COLUMNS"
              :key="column"
              class="text-start py-3 px-5 font-medium text-sm text-n-slate-12 whitespace-nowrap"
            >
              {{ $t(`STATION_REPORTS.TABLE.${column}`) }}
            </th>
          </tr>
        </thead>
        <tbody class="divide-y divide-n-container">
          <tr
            v-for="report in reports"
            :key="`${report.conversation_id}-${report.station}-${report.connector}-${report.type}-${report.source}`"
            class="hover:bg-n-slate-2 dark:hover:bg-n-solid-3 transition-colors text-sm text-n-slate-12 align-top"
          >
            <td class="py-4 px-5 whitespace-nowrap text-n-slate-11">
              {{ messageStamp(report.created_at, 'dd.MM.yyyy HH:mm') }}
            </td>
            <td class="py-4 px-5 font-medium">{{ report.station }}</td>
            <td class="py-4 px-5 whitespace-nowrap">
              {{ report.connector || '—' }}
            </td>
            <td class="py-4 px-5 whitespace-nowrap">
              {{ $t(`STATION_REPORTS.TYPES.${report.type.toUpperCase()}`) }}
            </td>
            <td class="py-4 px-5 min-w-64 break-words">
              {{ report.problem }}
            </td>
            <td class="py-4 px-5 whitespace-nowrap text-n-slate-11">
              {{ $t(`STATION_REPORTS.SOURCES.${report.source.toUpperCase()}`) }}
            </td>
            <td class="py-4 px-5">
              <div class="flex flex-col gap-0.5">
                <span>{{ report.contact_name || '—' }}</span>
                <span class="text-n-slate-11">{{ report.phone }}</span>
                <span class="text-n-slate-11">{{ report.email }}</span>
              </div>
            </td>
            <td class="py-4 px-5">
              <router-link
                :to="conversationRoute(report.conversation_id)"
                class="text-n-blue-11 hover:underline"
              >
                {{ `#${report.conversation_id}` }}
              </router-link>
            </td>
          </tr>
        </tbody>
      </table>
    </div>
  </div>
</template>
