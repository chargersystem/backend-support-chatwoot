/* global axios */
import ApiClient from './ApiClient';

class StationReportsAPI extends ApiClient {
  constructor() {
    super('station_reports', { accountScoped: true, apiVersion: 'v2' });
  }

  get(params) {
    return axios.get(this.url, { params });
  }

  download(params) {
    return axios.get(`${this.url}/download`, { params });
  }
}

export default new StationReportsAPI();
