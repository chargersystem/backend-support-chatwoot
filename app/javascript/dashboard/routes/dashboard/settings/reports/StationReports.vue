<script setup>
import { ref, computed, onMounted, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { subDays } from 'date-fns';
import { debounce } from '@chatwoot/utils';
import { useAlert } from 'dashboard/composables';
import { getUnixStartOfDay, getUnixEndOfDay } from 'helpers/DateHelper';
import {
  downloadCsvFile,
  generateFileName,
} from 'dashboard/helper/downloadHelper';
import { DATE_RANGE_TYPES } from 'dashboard/components/ui/DatePicker/helpers/DatePickerHelper';
import StationReportsAPI from 'dashboard/api/stationReports';
import WootDatePicker from 'dashboard/components/ui/DatePicker/DatePicker.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import Input from 'dashboard/components-next/input/Input.vue';
import Select from 'dashboard/components-next/select/Select.vue';
import PaginationFooter from 'dashboard/components-next/pagination/PaginationFooter.vue';
import ReportHeader from './components/ReportHeader.vue';
import StationReportsTable from './components/StationReportsTable.vue';

const PAGE_SIZE = 25;
const SEARCH_DELAY_MS = 400;
const TYPES = [
  'broken_part',
  'danger',
  'charge_failed',
  'no_connection',
  'out_of_order',
  'stuck_connector',
  'low_power',
  'power_supply',
  'service',
  'occupied',
  'other',
];
const SOURCES = ['customer', 'system'];
const BYTE_ORDER_MARK = '﻿';

const { t } = useI18n();

const dateRange = ref([subDays(new Date(), 29), new Date()]);
const rangeType = ref(DATE_RANGE_TYPES.LAST_30_DAYS);
const station = ref('');
const type = ref('');
const source = ref('');
const reports = ref([]);
const isLoading = ref(true);
const hasFailed = ref(false);
const currentPage = ref(1);
let latestRequest = 0;

const filters = computed(() => ({
  from: getUnixStartOfDay(dateRange.value[0]),
  to: getUnixEndOfDay(dateRange.value[1]),
  station: station.value.trim() || undefined,
  type: type.value || undefined,
  source: source.value || undefined,
}));

const typeOptions = computed(() => [
  { value: '', label: t('STATION_REPORTS.ALL_TYPES') },
  ...TYPES.map(value => ({
    value,
    label: t(`STATION_REPORTS.TYPES.${value.toUpperCase()}`),
  })),
]);

const sourceOptions = computed(() => [
  { value: '', label: t('STATION_REPORTS.ALL_SOURCES') },
  ...SOURCES.map(value => ({
    value,
    label: t(`STATION_REPORTS.SOURCES.${value.toUpperCase()}`),
  })),
]);

const visibleReports = computed(() => {
  const start = (currentPage.value - 1) * PAGE_SIZE;
  return reports.value.slice(start, start + PAGE_SIZE);
});

const fetchReports = async () => {
  latestRequest += 1;
  const request = latestRequest;
  isLoading.value = true;
  try {
    const { data } = await StationReportsAPI.get(filters.value);
    if (request !== latestRequest) return;
    reports.value = data;
    hasFailed.value = false;
    currentPage.value = 1;
  } catch {
    if (request !== latestRequest) return;
    reports.value = [];
    hasFailed.value = true;
  }
  isLoading.value = false;
};

const searchStation = debounce(fetchReports, SEARCH_DELAY_MS, false);

const onDateRangeChange = ([from, to, selectedRange]) => {
  dateRange.value = [from, to];
  rangeType.value = selectedRange || DATE_RANGE_TYPES.CUSTOM_RANGE;
  fetchReports();
};

const downloadReports = async () => {
  try {
    const { data } = await StationReportsAPI.download(filters.value);
    const fileName = generateFileName({
      type: 'station-problems',
      to: filters.value.to,
    });
    downloadCsvFile(fileName, `${BYTE_ORDER_MARK}${data}`);
  } catch {
    useAlert(t('STATION_REPORTS.DOWNLOAD_FAILED'));
  }
};

watch([type, source], fetchReports);

onMounted(fetchReports);
</script>

<template>
  <ReportHeader
    :header-title="$t('STATION_REPORTS.HEADER')"
    :header-description="$t('STATION_REPORTS.DESCRIPTION')"
  >
    <Button
      :label="$t('STATION_REPORTS.DOWNLOAD')"
      icon="i-ph-download-simple"
      size="sm"
      :disabled="!reports.length"
      @click="downloadReports"
    />
  </ReportHeader>

  <div class="flex flex-col gap-6">
    <div class="flex flex-col flex-wrap items-start gap-2 md:flex-row">
      <WootDatePicker
        v-model:date-range="dateRange"
        v-model:range-type="rangeType"
        @date-range-changed="onDateRangeChange"
      />
      <Input
        v-model="station"
        size="sm"
        class="w-full md:w-56"
        :placeholder="$t('STATION_REPORTS.SEARCH_PLACEHOLDER')"
        @input="searchStation"
      />
      <Select
        v-model="type"
        :options="typeOptions"
        :aria-label="$t('STATION_REPORTS.TABLE.TYPE')"
      />
      <Select
        v-model="source"
        :options="sourceOptions"
        :aria-label="$t('STATION_REPORTS.TABLE.SOURCE')"
      />
    </div>
    <StationReportsTable
      :reports="visibleReports"
      :is-loading="isLoading"
      :has-failed="hasFailed"
    />
    <PaginationFooter
      v-if="reports.length > PAGE_SIZE"
      v-model:current-page="currentPage"
      :total-items="reports.length"
      :items-per-page="PAGE_SIZE"
    />
  </div>
</template>
